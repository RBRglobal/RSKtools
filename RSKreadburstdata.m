function RSK = RSKreadburstdata(RSK, varargin)

% RSKreadburstdata - Read the burst data tables from events.
%
% Syntax:  [RSK] = RSKreadburstdata(RSK, [OPTIONS])
%
% Reads the burst data tables from the RSK file previously opened with
% RSKopen(). Will either read the entire burst data structure, or a subset
% specified by 't1' and 't2'. Use in conjunction with readevents to
% separate bursts.
%
% The function probes the SQLite schema and reads from the appropriate
% burst-data table for the file's version. v3.2.0 uses ``dataWave``,
% v3.0.0 transitional uses ``dataBurst``, and v2 (EPdesktop/full) uses
% ``burstData``. For v3.0.0+ multi-schedule files only schedule 1 is
% read into RSK.burstData; per-schedule burst access is a future
% extension.
% 
% Inputs: 
%    [Required] - RSK - Structure containing the logger metadata returned 
%                       by RSKopen. 
%
%    [Optional] - t1 - Start time for range of data to be read, specified
%                       using the MATLAB datenum format. 
%                 t2 - End time for range of data to be read, specified
%                       using the MATLAB datenum format. 
%
% Outputs:
%    RSK - Structure containing the logger metadata, along with the
%          added burstData fields. Note: any data previously in the
%          burstData field is replaced.
%
% Example: 
%    rsk = RSKreadburstdata(rsk);
%
% See also: RSKopen, RSKplotburstdata, readevents.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-05-28


p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 't1', [], @isnumeric);
addParameter(p, 't2', [], @isnumeric);
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
t1 = p.Results.t1;
t2 = p.Results.t2;


if isempty(t1)
    t1 = RSK.epochs.startTime;
end
if isempty(t2)
    t2 = RSK.epochs.endTime;
end
t1 = datenum2rsktime(t1);
t2 = datenum2rsktime(t2);

tables = doSelect(RSK, 'SELECT name FROM sqlite_master WHERE type="table"');
tableNames = {tables.name};

% Detect burst-data table name (varies by schema version):
%   v3.2.0:              dataWave   (same shape as data, WITHOUT ROWID)
%   v3.0.0 transitional: dataBurst
%   v2 (EPdesktop/full): burstData
% Probe sqlite_master rather than relying on dbInfo.version, because some
% files report v3.0.0 but actually carry the v3.2.0 dataWave table.
if any(strcmpi(tableNames, 'dataWave'))
    burstTable = 'dataWave';
elseif any(strcmpi(tableNames, 'dataBurst'))
    burstTable = 'dataBurst';
elseif any(strcmpi(tableNames, 'burstData'))
    burstTable = 'burstData';
else
    RSKwarning('No burst data table in the rsk file.')
    return
end

version = RSK.dbInfo.version;
isV3 = str2double(version(1)) >= 3;

if isV3
    % v3.0.0+ schema: column is `timestamp` (not `tstamp`), rows are filtered
    % by `scheduleId`. We default to scheduleId = 1 because RSK.burstData is
    % a single struct; promoting it to a per-schedule cell array
    % (RSK.burstDataArrays) is deferred — pyrsktools has the same deferral
    % on RSK.processedData. Build the SELECT dynamically because the channel
    % column count varies; use arrangedataV300-style extraction directly
    % (arrangedata() assumes the v2 column layout).
    burstColumns = doSelect(RSK, ['PRAGMA table_info(' burstTable ')']);
    channelColumns = {};
    for col = 1:length(burstColumns)
        colName = burstColumns(col).name;
        if ~isempty(regexp(colName, '^channel\d+$', 'once'))
            channelColumns{end+1} = colName;
        end
    end

    selectFields = [{'timestamp/1.0 AS tstamp'}, channelColumns];
    sql = ['SELECT ' strjoin(selectFields, ', ') ...
           ' FROM ' burstTable ...
           ' WHERE timestamp BETWEEN ' num2str(t1) ' AND ' num2str(t2) ...
           ' AND scheduleId = 1' ...
           ' ORDER BY timestamp'];

    results = doSelect(RSK, sql);
    if isempty(results)
        RSKwarning('No burst data found in that interval')
        return
    end

    % Extract directly (mirrors RSKreaddata's v3+ branch — arrangedata()
    % assumes v2 layout and is unsafe here).
    numSamples = length(results);
    tstamp_temp = [results.tstamp]';

    values_temp = zeros(numSamples, length(channelColumns));
    for ch = 1:length(channelColumns)
        channelDataCell = {results.(channelColumns{ch})};
        channelData = nan(numSamples, 1);
        for rowIdx = 1:numSamples
            if ~isempty(channelDataCell{rowIdx})
                channelData(rowIdx) = channelDataCell{rowIdx};
            end
        end
        values_temp(:, ch) = channelData;
    end

    results = struct();
    results.tstamp = tstamp_temp;
    results.values = values_temp;
else
    % v2 schema: existing SQL path
    sql = ['select tstamp/1.0 as tstamp,* from ' burstTable ...
           ' where tstamp/1.0 between ' num2str(t1) ' and ' num2str(t2) ...
           ' order by tstamp'];
    results = doSelect(RSK, sql);
    if isempty(results)
        RSKwarning('No burst data found in that interval')
        return
    end
    results = removeunuseddatacolumns(results);
    results = arrangedata(results);
end

results.tstamp = rsktime2datenum(results.tstamp');
results.values = results.values(:,getchannelindex(RSK,'pressure'));
RSK.burstData = results;

end
