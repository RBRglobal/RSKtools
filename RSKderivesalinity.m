function RSK = RSKderivesalinity(RSK,varargin)

% RSKderivesalinity - Calculate practical salinity.
%
% Syntax:  [RSK] = RSKderivesalinity(RSK,[OPTIONS])
%
% Derives salinity using either TEOS-10 library
% (http://www.teos-10.org/software.htm) or sea water library
% (http://www.cmar.csiro.au/datacentre/ext_docs/seawater.htm).
% Default is TEOS-10. The result is added to the RSK data structure,
% and the channel list is updated. If salinity is already in the RSK
% data structure (i.e., from Ruskin), it will be overwritten.
%
% Salinity is NaN where it is not positive: conductivity at or near zero
% (e.g. the instrument is out of the water) has no meaningful salinity,
% and NaN keeps those samples out of anything derived from salinity.
%
% Sea pressure dependency: if the Sea Pressure channel is absent, it is
% auto-derived via RSKderiveseapressure using the default atmospheric
% pressure (10.1325 dbar) and a warning is issued. If the Sea Pressure
% channel exists but is entirely NaN, an error is raised instead of
% auto-deriving. To control the atmospheric pressure, call
% RSKderiveseapressure (with 'patm',...) first. On v3.x files, where
% derived columns are pre-created as all-NaN, derive sea pressure before
% calling this function.
%
% Inputs:
%    [Required] - RSK - Structure containing the logger metadata and data.
%
%    [Optional] - seawaterLibrary - Specify which library to use, should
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
%    RSK - Updated structure containing practical salinity.
%
% Example:
%    rsk = RSKderivesalinity(rsk);
%    OR
%    rsk = RSKderivesalinity(rsk,'seawaterLibrary','seawater');
%
% See also: RSKcalculateCTlag.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-12-07


rsksettings = RSKsettings;

validSeawaterLibrary = {'TEOS-10','seawater'};
checkSeawaterLibrary = @(x) any(validatestring(x,validSeawaterLibrary));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'seawaterLibrary', rsksettings.seawaterLibrary, checkSeawaterLibrary);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
seawaterLibrary = p.Results.seawaterLibrary;
schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);

checkDataField(RSK)
checkSeawaterLibraryExistence(seawaterLibrary)

RSK = addchannelmetadata(RSK, 'shortName','sal_00', 'longName','Salinity', 'units','PSU', 'unitsPlainText','PSU');
[Ccol,Tcol,Scol] = getchannelindex(RSK,{'Conductivity','Temperature','Salinity'});
[RSK, SPcol] = getseapressure(RSK);
channel_list = casttovector(Ccol,Tcol,SPcol);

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
        C = data(ndx).values(:, Ccol);
        T = data(ndx).values(:, Tcol);
        SP = data(ndx).values(:, SPcol);

        if strcmpi(seawaterLibrary,'TEOS-10')
            salinity = gsw_SP_from_C(C, T, SP);
        else
            salinity = sw_salt(C/sw_c3515, T, SP);
        end
        % Conductivity at the sensor's noise floor gives a salinity at or
        % below zero, which GSW-Matlab returns as 0 rather than NaN (and
        % sw_salt can return as complex for negative conductivity).
        salinity(imag(salinity) ~= 0 | ~(real(salinity) > 0)) = NaN;
        salinity = real(salinity);

        RSK.dataArrays{scheduleId}(ndx).values(:, Scol) = salinity;
    end

    logentry = sprintf('Practical Salinity%s derived using %s library.', scheduletag(RSK, scheduleId), seawaterLibrary);
    RSK = RSKappendtolog(RSK, logentry);
end

RSK = appendnanchannel(RSK, schedule_list, Scol);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
