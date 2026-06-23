function [RSK] = RSKderivedepth(RSK, varargin)

% RSKderivedepth - Calculate depth from pressure.
%
% Syntax:  [RSK] = RSKderivedepth(RSK, [OPTION])
%
% Calculates depth from pressure and adds the channel metadata in the
% appropriate fields. If the data elements already have a 'depth' channel,
% it is replaced. Users could specify either 'TEOS-10' or 'seawater'
% toolbox to use, if it exists. Otherwise, depth is calculated using
% the Saunders & Fofonoff method.
%
% Sea pressure dependency: if the Sea Pressure channel is absent, it is
% auto-derived via RSKderiveseapressure using the default atmospheric
% pressure (10.1325 dbar) and a warning is issued. If the Sea Pressure
% channel exists but is entirely NaN, an error is raised instead of
% auto-deriving. To use a different atmospheric pressure, call
% RSKderiveseapressure (with 'patm',...) first. On v3.x files, where
% derived columns are pre-created as all-NaN, derive sea pressure before
% calling this function.
%
% Inputs:
%    [Required] - RSK - Structure containing the logger metadata and data
%
%    [Optional] - latitude - Location of the pressure measurement in
%                       decimal degrees. Default is 45.
%
%               - seawaterLibrary - Specify which library to use, should
%                 be either 'TEOS-10' or 'seawater', default is TEOS-10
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
%    RSK - RSK structure containing the depth data
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01


rsksettings = RSKsettings;

validSeawaterLibrary = {'TEOS-10','seawater'};
checkSeawaterLibrary = @(x) any(validatestring(x,validSeawaterLibrary));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'latitude', rsksettings.latitude, @isnumeric);
addParameter(p, 'seawaterLibrary', rsksettings.seawaterLibrary, checkSeawaterLibrary);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
latitude = p.Results.latitude;
seawaterLibrary = p.Results.seawaterLibrary;
schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);

checkDataField(RSK)

hasTEOS = ~isempty(which('gsw_z_from_p'));
hasSW = ~isempty(which('sw_dpth'));

RSK = addchannelmetadata(RSK,  'shortName','dpth01','longName', 'Depth', 'units','m','unitsPlainText','m');
Dcol = getchannelindex(RSK, 'Depth');
[RSK, SPcol] = getseapressure(RSK);
channel_list = casttovector(SPcol);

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
        seapressure = data(ndx).values(:, SPcol);
        if hasTEOS && strcmpi(seawaterLibrary,'TEOS-10')
            depth = -gsw_z_from_p(seapressure, latitude);
        elseif hasSW && strcmpi(seawaterLibrary,'seawater')
            depth = sw_dpth(seapressure, latitude);
        else
            x = (sin(latitude/57.29578)).^2;
            gr = 9.780318*(1.0 + (5.2788e-3 + 2.36e-5*x).*x) + 1.092e-6.*seapressure;
            depth = (((-1.82e-15*seapressure + 2.279e-10).*seapressure - 2.2512e-5).*seapressure + 9.72659).*seapressure;
            depth = depth./gr;
        end
        RSK.dataArrays{scheduleId}(ndx).values(:, Dcol) = depth;
    end

    logentry = sprintf('Depth calculated%s using a latitude of %d degrees.', scheduletag(RSK, scheduleId), latitude);
    RSK = RSKappendtolog(RSK, logentry);
end

RSK = appendnanchannel(RSK, schedule_list, Dcol);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
