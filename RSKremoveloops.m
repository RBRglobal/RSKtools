function [RSK, flagidx] = RSKremoveloops(RSK, varargin)

% RSKremoveloops - Remove data exceeding a threshold profiling rate and 
% with reversed pressure (loops).
%
% Syntax: [RSK, flagidx] = RSKremoveloops(RSK, [OPTIONS])
% 
% Identifies and flags data obtained when the logger vertical profiling
% speed falls below a threshold value or when the logger reversed the
% desired cast direction (forming a loop). The flagged data is replaced 
% with NaNs. All logger channels except depth are affected.    
% 
% Profiling speed is estimated by differentiating depth. The depth channel 
% is first smoothed with a 3-point running average to reduce noise. 
% 
% Inputs:
%   [Required] - RSK - RSK structure with logger data and metadata
%
%   [Optional] - profile - Profile number. Defaults to all profiles.
%
%                direction - 'up' for upcast, 'down' for downcast, or
%                      'both' for all. Defaults to all directions available.
% 
%                threshold - Minimum speed at which the profile must
%                      be taken. Defaults to 0.25 m/s.
%
%                accelerationThreshold - Minimum acceleration magnitude
%                      below which samples are also flagged. Used in
%                      combination with the speed threshold. Defaults
%                      to -Inf (disabled).
%
%                visualize - To give a diagnostic plot on specified profile
%                      number(s). Original, processed data and flagged
%                      data will be plotted to show users how the algorithm
%                      works. Default is 0.
%
%                 schedule - Schedule to work on. Can be a schedule name
%                       (string) or
%                       'default'. Here 'default' is the reserved generic
%                       default selector, not a literal label: it resolves
%                       to the schedule with the most non-NaN Conductivity
%                       samples, then Temperature, then schedule 1.
% Outputs:
%    RSK - Structure with data filtered by threshold profiling speed and
%          removal of loops.
%
%    flagidx - Index of the samples that are filtered.
%
% Example: 
%    rsk = RSKopen('file.rsk');
%    rsk = RSKreadprofiles(rsk);
%    rsk = RSKremoveloops(rsk);
%    OR
%    rsk = RSKremoveloops(rsk,'profile',7:9,'direction','down','threshold',0.3,'visualize',8);
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01


rsksettings = RSKsettings;

validDirections = {'down', 'up', 'both'};
checkDirection = @(x) any(validatestring(x,validDirections));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'profile', [], @isnumeric);
addParameter(p, 'direction', [], checkDirection);
addParameter(p, 'threshold', rsksettings.loopThreshold, @isnumeric);
addParameter(p, 'accelerationThreshold', -Inf, @isnumeric);
addParameter(p, 'visualize', 0, @isnumeric);
addParameter(p, 'schedule', 'default', @(x) ischar(x) || isnumeric(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
profile = p.Results.profile;
direction = lower(p.Results.direction);
threshold = p.Results.threshold;
accelerationThreshold = p.Results.accelerationThreshold;
visualize = p.Results.visualize;
schedule = p.Results.schedule;
scheduleId = resolveschedule(RSK, schedule);

data = RSK.dataArrays{scheduleId};


checkDataField(RSK)
try
    Dcol = getchannelindex(RSK, 'Depth');
catch
    RSKerror('RSKremoveloops requires a depth channel to calculate velocity (m/s). Use RSKderivedepth...');
end

castidx = getdataindex(RSK, profile, direction,'scheduleId',scheduleId);
if visualize ~= 0; 
    [raw, diagndx] = checkDiagPlot(RSK, visualize, direction, castidx,scheduleId); 
    diagChanCol = [getchannelindex(RSK, 'Conductivity'), getchannelindex(RSK, 'Temperature')];
end

k = 1;
for ndx = castidx
    d = data(ndx).values(:,Dcol);
    depth = runavg(d, 3, 'nan');
    time = data(ndx).tstamp;

    velocity = calculatevelocity(depth, time);
    acc = calculatevelocity(velocity, time);
    
    if getcastdirection(depth, 'up')
        flag = velocity > -threshold | acc > -accelerationThreshold;
        cm = cummin(depth);
        flag((depth - cm) > 0) = true;
    else
        flag = velocity < threshold | acc < accelerationThreshold; 
        cm = cummax(depth);
        flag((depth - cm) < 0) = true;
    end
    
    flagChannels = ~ismember({RSK.channels.longName},{'Depth','Pressure','Sea Pressure'});
    data(ndx).values(flag,flagChannels) = NaN;
    flagidx(k).index = find(flag);  
    RSK.dataArrays{scheduleId} = data;
    if visualize ~= 0      
        for d = diagndx;
            if ndx == d;
                figure
                doDiagPlot(RSK,raw,'index',find(flag),'ndx',ndx,'channelidx',diagChanCol,'fn',mfilename,'scheduleId',scheduleId); 
            end
        end
    end 
    k = k + 1;
end


logdata = logentrydata(RSK, profile, direction);
logentry = ['Schedule ' num2str(scheduleId) ' samples measured at a profiling velocity less than ' num2str(threshold) ' m/s were replaced with NaN on ' logdata '.'];
RSK = RSKappendtolog(RSK, logentry);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
