function RSK = RSKderivevelocity(RSK, varargin)

% RSKderivevelocity - Calculate velocity from depth and time.
%
% Syntax:  [RSK] = RSKderivevelocity(RSK, [OPTIONS])
%
% Differentiates depth to estimate the profiling speed. The depth channel
% is first smoothed with a 'windowLength' running average to reduce noise.
%
% Inputs:
%   [Required] - RSK - Structure containing the logger metadata and data
%
%   [Optional] - windowLength - The total size of the filter window used
%                       to filter depth. Must be odd. Default is 3.
%
%                 schedules - schedule(s) to derive for. Default is 'all'.
%                 Can be 'all', 'default', a schedule label string,
%                 or a cell array of label
%                 strings. Here 'default' is the reserved
%                 generic default selector, not a literal label: it
%                 resolves to the schedule with the most non-NaN
%                 Conductivity samples, then Temperature, then schedule 1.
%
% Outputs:
%    RSK - RSK structure containing the velocity data.
%
% See also: RSKremoveloops, calculatevelocity.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'windowLength', 3, @isnumeric);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
windowLength = p.Results.windowLength;
schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);

checkDataField(RSK)

try
    Dcol = getchannelindex(RSK, 'Depth');
catch
    RSKerror('RSKcalculatevelocity requires a depth channel to calculate velocity (m/s). Use RSKderivedepth...');
end

RSK = addchannelmetadata(RSK, 'shortName','pvel00', 'longName','Velocity', 'units','m/s', 'unitsPlainText','m/s');
Vcol = getchannelindex(RSK, 'Velocity');
channel_list = casttovector(Dcol);

% Fetch the required data for each schedule
if RSK.scheduleNumber > 1
    dataref = getrefdataset(RSK, channel_list);
    data_list = filldataset(RSK, schedule_list, channel_list, dataref);
else
    data_list = {RSK.dataArrays{1}};
end

% Compute for each schedule
for i = 1:numel(data_list)
    data = data_list{i};
    scheduleId = schedule_list(i);

    castidx = getdataindex(RSK,'scheduleId',scheduleId);
    for ndx = castidx
        d = data(ndx).values(:,Dcol);
        depth = runavg(d, windowLength, 'nan');
        time = data(ndx).tstamp;
        vel = calculatevelocity(depth, time);

        RSK.dataArrays{scheduleId}(ndx).values(:,Vcol) = vel;
    end

    logentry = sprintf('Profiling velocity%s calculated from depth filtered with a windowLength of %s samples.', scheduletag(RSK, scheduleId), num2str(windowLength));
    RSK = RSKappendtolog(RSK, logentry);
end

RSK = appendnanchannel(RSK, schedule_list, Vcol);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
