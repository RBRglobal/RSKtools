function RSK = RSKreaddata(RSK, varargin)

% RSKreaddata - Read the data tables from an RBR RSK SQLite file.
%
% Syntax:  [RSK] = RSKreaddata(RSK, [OPTIONS])
% 
% Reads the actual data tables from the RSK file previously opened
% with RSKopen(). Will either read the entire data structure, or a subset
% specified by the 't1' and 't2' arguments.
%
% Note: If the file type is 'skinny' the file has to be opened with
% Ruskin before RSKtools can read the data because the data is in a
% raw bin file.
% 
% Inputs: 
%    [Required] - RSK - Structure containing the logger metadata returned 
%                       by RSKopen. If provided as the only argument the 
%                       data for the entire file is read. Depending on the 
%                       amount of data in your dataset, and the amount of 
%                       memory on your computer, you can read bigger or 
%                       smaller chunks before Matlab complains and runs out
%                       of memory. 
%
%    [Optional] - t1 - Start time for range of data to be read, specified
%                       using the MATLAB datenum format. 
%
%                 t2 - End time for range of data to be read, specified
%                       using the MATLAB datenum format. 
%
%
% Outputs:
%    RSK - Structure containing the logger metadata, along with the
%          added 'data' fields. Note: This function replaces all entries
%          and elements in the data field. 
%
% Example: 
%    rsk = RSKopen('sample.rsk');  
%    % Read 1/2 day of data since logger started.
%    rsk = RSKreaddata(rsk, 't2', rsk.epochs.startTime+0.5);
%
% See also: RSKopen, RSKreadburstdata.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-07-09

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
t1 = round(datenum2rsktime(t1));
t2 = round(datenum2rsktime(t2));

if t2 <= t1
    RSKerror('The end time (t2) must be greater (later) than the start time (t1).')
end



%% Check if file type is skinny
if strcmp(RSK.dbInfo(end).type, 'skinny')
    RSKerror('File must be opened in Ruskin before RSKtools can read the data.');
end



%% Load data
version = RSK.dbInfo.version;

% Check which fields exist in the data table (do this once before the loop)
if str2double(version(1)) >= 3
    dataColumns = doSelect(RSK, 'PRAGMA table_info(data)');
    hasId = any(strcmp({dataColumns.name}, 'id'));
    hasDatasetId = any(strcmp({dataColumns.name}, 'datasetId'));
    hasSampleIndex = any(strcmp({dataColumns.name}, 'sampleIndex'));
end

RSK.dataArrays = cell(RSK.scheduleNumber, 1);
for i = 1:RSK.scheduleNumber
    if str2double(version(1)) >= 3
        % Build query dynamically based on available fields
        % NOTE: arrangedataV300 expects tstamp to be at position 4 in the struct
        % So we need to maintain the order: field1, field2, field3, tstamp, ...
        selectFields = {};
        
        % Position 1: id or NULL
        if hasId
            selectFields{end+1} = 'id AS id';
        else
            selectFields{end+1} = 'NULL AS id';
        end
        
        % Position 2: datasetId or NULL
        if hasDatasetId
            selectFields{end+1} = 'datasetId AS datasetId';
        else
            selectFields{end+1} = 'NULL AS datasetId';
        end
        
        % Position 3: scheduleId (always present)
        selectFields{end+1} = 'scheduleId AS scheduleId';
        
        % Position 4: tstamp (required by arrangedataV300)
        selectFields{end+1} = 'timestamp/1.0 AS tstamp';
        
        % Position 5: sampleIndex or NULL
        if hasSampleIndex
            selectFields{end+1} = 'sampleIndex AS sampleIndex';
        else
            selectFields{end+1} = 'NULL AS sampleIndex';
        end
        
        % Get channel column names dynamically
        channelColumns = {};
        for col = 1:length(dataColumns)
            colName = dataColumns(col).name;
            % Only include channel columns (channel01, channel02, etc.)
            if ~isempty(regexp(colName, '^channel\d+$', 'once'))
                channelColumns{end+1} = colName;
            end
        end
        
        % Add channel columns to select fields
        selectFields = [selectFields, channelColumns];
        
        dataquery = ['SELECT ' strjoin(selectFields, ', ') ' ' ...
                    'FROM data ' ...
                    'WHERE timestamp BETWEEN ' num2str(t1) ' AND ' num2str(t2) ' ' ...
                    'AND scheduleId = ' num2str(i) ' ' ...
                    'ORDER BY timestamp'];
    else
        dataquery = ['select tstamp/1.0 as tstamp,* from data where tstamp between ' num2str(t1) ' and ' num2str(t2) ' order by tstamp'];
    end

    results = doSelect(RSK, dataquery);
    if isempty(results)
        RSKwarning('No data found in that interval%s.', scheduletag(RSK, i))
        continue
    end

    if str2double(version(1)) < 3
        results = removeunuseddatacolumns(results);
        results = arrangedata(results);
    else
        % For version 3+, extract fields directly from the query result before arranging
        % This avoids position-based extraction which is fragile
        
        % Extract metadata fields directly from the results structure
        numSamples = length(results);
        
        % Extract id field (or generate if NULL)
        if isfield(results, 'id') && ~all(isnan([results.id]))
            id_temp = [results.id]';
        else
            id_temp = (1:numSamples)';
        end
        
        % Extract datasetId field (or query from schedule if NULL)
        if isfield(results, 'datasetId') && ~all(isnan([results.datasetId]))
            datasetId_temp = [results.datasetId]';
        else
            % Query the dataset table to find the datasetId for this schedule
            datasetQuery = ['SELECT id FROM dataset WHERE id IN ' ...
                           '(SELECT datasetId FROM schedule WHERE id = ' num2str(i) ')'];
            datasetResult = doSelect(RSK, datasetQuery);
            if ~isempty(datasetResult) && isfield(datasetResult, 'id')
                datasetId_temp = ones(numSamples, 1) * datasetResult.id;
            else
                datasetId_temp = ones(numSamples, 1);
            end
        end
        
        % Extract scheduleId field
        scheduleId_temp = [results.scheduleId]';
        
        % Extract tstamp field
        tstamp_temp = [results.tstamp]';
        
        % Extract sampleIndex field (or generate if NULL)
        if isfield(results, 'sampleIndex') && ~all(isnan([results.sampleIndex]))
            sampleIndex_temp = [results.sampleIndex]';
        else
            sampleIndex_temp = (1:numSamples)';
        end
        
        % Extract channel data - get all fields that match channel pattern
        resultFields = fieldnames(results);
        channelFields = resultFields(~cellfun(@isempty, regexp(resultFields, '^channel\d+$')));
        
        % Build channel data matrix
        values_temp = zeros(numSamples, length(channelFields));
        for ch = 1:length(channelFields)
            % Extract channel data - need to handle potential NaN/NULL values
            channelDataCell = {results.(channelFields{ch})};
            
            % Convert cell array to numeric, handling empty cells
            channelData = nan(numSamples, 1);
            for rowIdx = 1:numSamples
                if ~isempty(channelDataCell{rowIdx})
                    channelData(rowIdx) = channelDataCell{rowIdx};
                end
            end
            
            values_temp(:, ch) = channelData;
        end
        
        % Populate results structure with extracted data
        results = struct();
        results.tstamp = tstamp_temp;
        results.values = values_temp;
        results.id = id_temp;
        results.datasetId = datasetId_temp;
        results.scheduleId = scheduleId_temp;
        results.sampleIndex = sampleIndex_temp;
    end

    if str2double(version(1)) >= 3
        % Data already extracted above, no need for additional processing
    else % manually set scheduleId and datasetId for old schema
        results.datasetId = ones(size(results.values, 1), 1);
        results.scheduleId = ones(size(results.values, 1), 1);
    end

    t=results.tstamp';
    results.tstamp = rsktime2datenum(t);

    isCoda = isfield(RSK,'instruments') && isfield(RSK.instruments,'model') && strcmpi(RSK.instruments.model,'RBRcoda');
    isBPR = isfield(RSK,'instruments') && isfield(RSK.instruments,'model') && strncmpi(RSK.instruments.model,'RBRquartz',9);
    if ~strcmpi(RSK.dbInfo(end).type, 'EPdesktop') && ~isCoda && ~isBPR
        % Use unfiltered instrumentChannels to properly map data columns
        % RSK.instrumentChannels has already been filtered by removenonmarinechannels
        if isfield(RSK,'instrumentChannels_unfiltered')
            instrumentChannels = RSK.instrumentChannels_unfiltered;
        elseif isfield(RSK,'instrumentChannels')
            instrumentChannels = RSK.instrumentChannels;
        else
            instrumentChannels = [];
        end
        
        if ~isempty(instrumentChannels) && isfield(instrumentChannels,'channelStatus')
            % Filter out derived channels (bit 3)
            ind = logical(bitget([instrumentChannels.channelStatus],3));
            instrumentChannels(ind) = [];
            
            % Check for hidden channels (bit 1)
            isHidden = logical(bitget([instrumentChannels.channelStatus],1));          
            if ~RSK.toolSettings.readHiddenChannels
                results.values = results.values(:,~isHidden);
            end
        end
    end

    % Store all schedules in cell array
    RSK.dataArrays{i} = results;

end

    % Option D: set RSK.data as user-facing snapshot of first schedule.
    % All internal code reads/writes via RSK.dataArrays{scheduleId} only.
    RSK.data = RSK.dataArrays{1};

%% Calculate Salinity
% NOTE : We no longer automatically derive salinity when you read data from
% database. Use RSKderivesalinity(RSK) to calculate salinity.

end