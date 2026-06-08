function [RSK, trimidx] = RSKtrim(RSK, varargin)

% RSKtrim - Remove or replace values that fall in a certain range.
%
% Syntax:  [RSK, trimidx] = RSKtrim(RSK, 'reference', 'referenceChannelName', ...
%                           'range', [x1 x2], [OPTIONS])
% 
% Flags values that fall within the range of the specified reference
% channel, time, or index.  Flagged samples can be replaced with NaN
% or removed or interpolated by neighbouring points.
%
% Inputs: 
%    [Required] - RSK - Input RSK structure
%
%                 reference - Channel that determines which samples will be
%                       in the range and trimmed. To trim according to time,
%                       use 'time', or, to trim by index, choose 'index'.  
%
%                 range - A 2 element vector of minimum and maximum
%                       values. The samples in 'reference' that fall within
%                       the range (including the edges) will be trimmed.
%                       If 'reference' is 'time', then range must be in
%                       Matlab datenum format.
%
%    [Optional] - channel - Apply the flag to specified channels.
%                       Default is all channels. When action is set to 
%                       'remove`, specifying channel will not work.
%
%                 profile - Profile number. Default is to operate
%                       on all profiles.
%
%                 direction - 'up' for upcast, 'down' for downcast, or
%                       'both' for all. Defaults to all directions 
%                       available.              
%                           
%                 action - Action to apply to the flagged values.  Can be 
%                       'nan' (default) or 'remove' or 'interp'.
%
%                 visualize - To give a diagnostic plot on specified
%                       profile number(s). Original, processed data and  
%                       flagged data will be plotted to show users how the 
%                       algorithm works. Default is 0.
%
%                 schedule - Schedule to work on. Can be a schedule name
%                       (string) or
%                       'default'. Here 'default' is the reserved generic
%                       default selector, not a literal label: it resolves
%                       to the schedule with the most non-NaN Conductivity
%                       samples, then Temperature, then schedule 1.
% Outputs:
%    RSK - Structure with trimmed channel values.
%
%    trimidx - Index of trimmed samples.
%
% Example:
%
% Replace data acquired during a shallow surface soak with NaN:
%    rsk = RSKtrim(rsk, 'reference', 'sea pressure', 'range', [-1 1]);
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01



validAction = {'remove', 'nan','interp'};
checkAction = @(x) any(validatestring(x,validAction));

validDirections = {'down', 'up', 'both'};
checkDirection = @(x) any(validatestring(x,validDirections));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'reference','', @ischar);
addParameter(p, 'range',[], @isnumeric);
addParameter(p, 'channel','all');
addParameter(p, 'profile', [], @isnumeric);
addParameter(p, 'direction', [], checkDirection);
addParameter(p, 'action', 'nan', checkAction);
addParameter(p, 'visualize', 0, @isnumeric);
addParameter(p, 'schedule', 'default', @(x) ischar(x) || isnumeric(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
reference = lower(p.Results.reference);
range = p.Results.range;
channel = p.Results.channel;
profile = p.Results.profile;
direction = lower(p.Results.direction);
action = lower(p.Results.action);
visualize = p.Results.visualize;
schedule = p.Results.schedule;
scheduleId = resolveschedule(RSK, schedule);

data = RSK.dataArrays{scheduleId};


checkDataField(RSK)
if isempty(reference)
    RSKwarning('Please specify a reference channel to determine the range to be trimmed.')
    trimidx = [];
    return
end

if isempty(range)
    RSKwarning('Please specify a range for data to be trimmed.')
    trimidx = [];
    return
end

appliedchanCol = [];
channels = cellchannelnames(RSK, channel);
for chan = channels
    appliedchanCol = [appliedchanCol getchannelindex(RSK, chan{1})];
end
castidx = getdataindex(RSK, profile, direction,'scheduleId',scheduleId);

if visualize ~= 0; 
    [raw, diagndx] = checkDiagPlot(RSK, visualize, direction, castidx,scheduleId); 
end

trimcount=0;
for ndx =  castidx
    index=ndx;
    if strcmpi(reference, 'index')
        refdata = 1:size(data(index).values,1);
    elseif strcmpi(reference, 'time')
        refdata = data(index).tstamp;
    else
        channelCol = getchannelindex(RSK, reference);
        refdata = data(index).values(:, channelCol);
    end
    
    % Find indices
    trimindex = refdata >= range(1) & refdata <= range(2);
    nontrimindex = refdata < range(1) | refdata > range(2);
    trimidx(index).index = find(trimindex);
    
    switch action
      case 'remove'
        data(index).values(trimindex,:) = [];
        data(index).tstamp(trimindex,:) = [];
        if isfield(data(index), 'id')
            data(index).id(trimindex, :) = [];
        end
        
        if isfield(data(index), 'sampleIndex')
            data(index).sampleIndex(trimindex, :) = [];
        end
        data(index).datasetId(trimindex,:) = [];
        data(index).scheduleId(trimindex,:) = [];
        trimcount = trimcount +  length(trimindex);
      case 'nan'
        data(index).values(trimindex,appliedchanCol) = NaN;
      case 'interp'
        for c = appliedchanCol
            t = data(index).tstamp;
            x = data(index).values(:,c);
            y = x;
            y(trimindex) = interp1(t(nontrimindex), x(nontrimindex), t(trimindex));
            data(index).values(:,c) = y;
        end
    end

    RSK.dataArrays{scheduleId} = data;
    
    if visualize ~= 0      
        for d = diagndx;
            if index == d;
                figure
                doDiagPlot(RSK,raw,'index',find(trimindex),'ndx',index,'channelidx',appliedchanCol(1),'fn',mfilename); 
            end
        end
    end 

end

RSK = sortdataid(RSK);

% Log entry
logdata = logentrydata(RSK, profile, direction);

if strcmpi(reference, 'time')
    s1 = datestr(range(1));
    s2 = datestr(range(2));
elseif strcmpi(reference, 'index')
    s1 = num2str(range(1));
    s2 = num2str(range(2));
else
    s1 = num2str(range(1));
    s2 = [num2str(range(2)) ' ' RSK.channels(channelCol).units];
end

logentry = ['Schedule' num2str(scheduleId) ' Data with ' reference ' between ' s1 ' and ' s2 ' trimmed by method "' action '" on ' channel ' channels of ' logdata '.'];
RSK = RSKappendtolog(RSK, logentry);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
