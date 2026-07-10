function RSK = RSKsmooth(RSK, varargin)

% RSKsmooth - Apply a low pass filter on specified channel.
%
% Syntax:  [RSK] = RSKsmooth(RSK, 'channel', 'channelName', [OPTIONS])
% 
% Low-pass filter a specified channel or multiple channels with a
% running average or median.  The sample being evaluated is always in
% the centre of the filtering window to avoid phase distortion.  Edge
% effects are handled by mirroring the original time series.
%
% Inputs:
%    [Required] - RSK - Structure containing the logger data.
%
%    [Optional] - channel - Longname of channel to filter. Can be a
%                       single channel, or a cell array for multiple
%                       channels. Defaults to empty; if omitted, the
%                       function warns and returns without filtering.
%
%                 filter - The weighting function, 'boxcar' or 'triangle'.
%                       Use 'median' to compute the running median. 
%                       Defaults to 'boxcar.'
%
%                 profile - Profile number. Defaults to operate on all
%                       available profiles.  
%
%                 direction - 'up' for upcast, 'down' for downcast, or
%                       'both' for all. Defaults to all directions available.
%
%                 windowLength - The total size of the filter window. Must
%                       be odd. Default is 3.
%
%                 visualize - To give a diagnostic plot on specified
%                       profile number(s). Original and processed data will
%                       be plotted to show users how the algorithm works.
%                       Default is 0.
%
%                 schedule - Schedule to work on. Can be a schedule name
%                       (string) or
%                       'default'. Here 'default' is the reserved generic
%                       default selector, not a literal label: it resolves
%                       to the schedule with the most non-NaN Conductivity
%                       samples, then Temperature, then schedule 1.
% Outputs:
%    RSK - Structure with filtered values.
%
% Example: 
%    rsk = RSKopen('file.rsk');
%    rsk = RSKreadprofiles(rsk, 'profile', 1:10); 
%    rsk = RSKsmooth(rsk, 'channel', {'Temperature', 'Salinity'}, 'windowLength', 17);
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01


validFilterNames = {'median', 'boxcar', 'triangle'};
checkFilter = @(x) any(validatestring(x,validFilterNames));

validDirections = {'down', 'up', 'both'};
checkDirection = @(x) any(validatestring(x,validDirections));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'channel','');
addParameter(p, 'filter', 'boxcar', checkFilter);
addParameter(p, 'profile', [], @isnumeric);
addParameter(p, 'direction', [], checkDirection);
addParameter(p, 'windowLength', 3, @isnumeric);
addParameter(p, 'visualize', 0, @isnumeric);
addParameter(p, 'schedule', 'default', @(x) ischar(x) || isnumeric(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
channel = p.Results.channel;
filter = lower(p.Results.filter);
profile = p.Results.profile;
direction = lower(p.Results.direction);
windowLength = p.Results.windowLength;
visualize = p.Results.visualize;
schedule = p.Results.schedule;
scheduleId = resolveschedule(RSK, schedule);

data = RSK.dataArrays{scheduleId};

checkDataField(RSK)
if isempty(channel)
    RSKwarning('Please specify which channel(s) to apply the low pass filter.')
    return
end

chanCol = [];
channels = cellchannelnames(RSK, channel);
for chan = channels
    chanCol = [chanCol getchannelindex(RSK, chan)];
end
castidx = getdataindex(RSK, profile, direction,'scheduleId',scheduleId);

if visualize ~= 0; 
    [raw, diagndx] = checkDiagPlot(RSK, visualize, direction, castidx,scheduleId); 
end

for c = chanCol
    for ndx = castidx
        in = data(ndx).values(:,c);
        switch filter
            case 'boxcar'
                out = runavg(in, windowLength);
            case 'median'
                out = runmed(in, windowLength);
            case 'triangle'
                out = runtriang(in, windowLength);
        end      
        data(ndx).values(:,c) = out;       
    end
    logdata = logentrydata(RSK, profile, direction);
    logentry = sprintf('%s filtered using a %s filter with a %1.0f sample window on %s%s.', RSK.channels(c).longName, filter, windowLength, logdata, scheduletag(RSK, scheduleId));
    RSK = RSKappendtolog(RSK, logentry);
end

RSK.dataArrays{scheduleId} = data;

if visualize ~= 0      
    for d = diagndx;
        figure
        doDiagPlot(RSK,raw,'ndx',d,'channelidx',chanCol,'fn',mfilename,'scheduleId',scheduleId); 
    end
end

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
