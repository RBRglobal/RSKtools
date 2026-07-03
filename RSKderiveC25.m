function [RSK] = RSKderiveC25(RSK, varargin)

% RSKderiveC25 - Calculate specific conductivity at 25 degrees Celsius
%                in units of uS/cm.
%
% Syntax:  [RSK] = RSKderiveC25(RSK, [OPTIONS])
%
% This function computes the specific conductivity in uS/cm at 25
% degrees Celsius given the conductivity in mS/cm and temperature in
% degrees Celsius.  The default temperature sensitivity coefficient,
% alpha, is 0.0191 deg C-1.
%
% Inputs:
%    [Required] - RSK - Structure containing the logger metadata and data.
%
%    [Optional] - alpha - temperature coefficient, with default 0.0191 deg C-1.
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
%    RSK - Updated structure containing a new channel for specific conductivity.
%
% See also: RSKderivesalinity.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'alpha', 0.0191, @isnumeric);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
alpha = p.Results.alpha;
schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);


checkDataField(RSK)

Ccol = getchannelindex(RSK, 'Conductivity');
Tcol = getchannelindex(RSK, 'Temperature');

RSK = addchannelmetadata(RSK, 'shortName','scon00', 'longName','Specific Conductivity','units', 'uS/cm','unitsPlainText','uS/cm');
SCcol = getchannelindex(RSK, 'Specific Conductivity');
channel_list = casttovector(Ccol,Tcol);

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
        c25 = deri_speccond(data(ndx).values(:, Ccol), data(ndx).values(:, Tcol), alpha);
        RSK.dataArrays{scheduleId}(ndx).values(:, SCcol) = c25*1000;  % convert unit from mS/cm to uS/cm
    end

logentry = sprintf('Specific conductivity at 25 degrees Celsius%s is derived using temperature sensitivity coefficient of %s deg C-1.', scheduletag(RSK, scheduleId), num2str(alpha,4));
RSK = RSKappendtolog(RSK, logentry);

end

RSK = appendnanchannel(RSK, schedule_list, SCcol);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

%% Nested function
    function out = deri_speccond(c,t,alpha)
    out = c./(1 + alpha.*(t-25));
    end
end
