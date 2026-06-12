function RSK = readdownsample(RSK)

% readdownsample - Read downsample data from an opened RSK file. 
%
% Syntax:  [RSK] = readdownsample(RSK)
% 
% Reads downsample data from an opened RSK SQLite file, called from
% within RSKopen.
%
% Inputs:
%    RSK - Structure containing the logger metadata and downsamples
%          returned by RSKopen.
%
% Outputs:
%    RSK - Structure containing previously present logger metadata as well
%          as downsamples data.
%
% See also: RSKopen, RSKplotdownsample.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-03-30

p = inputParser;
addRequired(p, 'RSK', @isstruct);
parse(p, RSK);

RSK = p.Results.RSK;

version = RSK.dbInfo.version;

if str2double(version(1)) >= 3
    ratio_query = 'SELECT ratio from downsample_caches';
else
    ratio_query = 'select ratio from downsample_caches';
end

temp = doSelect(RSK, ratio_query);
if any(max([temp.ratio]) == 1) | isempty(temp)
    return
else
    if str2double(version(1)) >= 3
        downsample_timestamp_query = ['select timestamp/1.0 as tstamp, * from dataDownsample' num2str(max([temp.ratio])) ' order by timestamp'];
    else
        downsample_timestamp_query = ['select tstamp/1.0 as tstamp, * from downsample' num2str(max([temp.ratio])) ' order by tstamp'];
    end
    results = doSelect(RSK, downsample_timestamp_query);
    if isempty(results)
        return
    end
    
    results = removeunuseddatacolumns(results);
    results = arrangedata(results);

    results.tstamp = rsktime2datenum(results.tstamp');
    results.ratio = max([temp.ratio]);
    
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
        
    RSK.downsample = results;
end


end
