function [RSK] = RSKderivebuoyancy(RSK,varargin)

% RSKderivebuoyancy - Calculate buoyancy frequency N^2 and stability E.
%
% Syntax:  [RSK] = RSKderivebuoyancy(RSK,[OPTIONS])
%
% Derives buoyancy frequency and stability using either TEOS-10 GSW toolbox
% (http://www.teos-10.org/software.htm) or seawater toolbox. The result is
% added to the RSK data structure, and the channel list is updated.
%
% Dependencies: this function needs populated Salinity and Sea Pressure
% channels. Salinity is never auto-derived, so an absent or entirely-NaN
% Salinity channel raises an error (derive it first with
% RSKderivesalinity). Sea pressure, if absent, is auto-derived via
% RSKderiveseapressure with the default atmospheric pressure and a warning
% is issued; if it exists but is entirely NaN, an error is raised instead.
% On v3.x files, where derived columns are pre-created as all-NaN, derive
% in order: RSKderiveseapressure -> RSKderivesalinity -> RSKderivebuoyancy.
%
% Note: When using TEOS-10 toolbox, the function makes the assumption that
%       the Absolute Salinity anomaly is zero to simplify the calculation.
%       In other words, SA = SR.
%
% Inputs:
%   [Required] - RSK - Structure containing the logger metadata and data
%
%   [Optional] - latitude - Latitude in decimal degrees north [-90 ... +90]
%                When latitude is available from both optional input and
%                RSK.data structure, the optional input will override. When
%                neither source is available, it will use 45 as default.
%
%                seawaterLibrary - Specify which library to use, should
%                be either 'TEOS-10' or 'seawater', default is TEOS-10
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
%    RSK - Updated structure containing buoyancy frequency and stability.
%
% See also: RSKderivesalinity.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-02


rsksettings = RSKsettings;

validSeawaterLibrary = {'TEOS-10','seawater'};
checkSeawaterLibrary = @(x) any(validatestring(x,validSeawaterLibrary));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'latitude', [], @isnumeric);
addParameter(p, 'seawaterLibrary', rsksettings.seawaterLibrary, checkSeawaterLibrary);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
latitude = p.Results.latitude;
seawaterLibrary = p.Results.seawaterLibrary;
schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);

checkDataField(RSK)
checkSeawaterLibraryExistence(seawaterLibrary)

requiresalinity(RSK);
[RSK, SPcol] = getseapressure(RSK);
Tcol = getchannelindex(RSK, 'Temperature');
Scol = getchannelindex(RSK, 'Salinity');
channel_list = casttovector(Tcol,Scol,SPcol);

RSK = addchannelmetadata(RSK, 'shortName','buoy00', 'longName','Buoyancy Frequency Squared','units', '1/s^2','unitsPlainText','1.s-2');
N2col = getchannelindex(RSK, 'Buoyancy Frequency Squared');
RSK = addchannelmetadata(RSK, 'shortName','stbl00', 'longName','Stability', 'units','1/m','unitsPlainText','1/m');
STcol = getchannelindex(RSK, 'Stability');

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

    castidx = getdataindex(RSK, 'scheduleId', scheduleId);
    for ndx = castidx
        SP = data(ndx).values(:,SPcol);
        S = data(ndx).values(:,Scol);
        T = data(ndx).values(:,Tcol);

        % Re-resolve latitude for each cast. When the optional latitude input
        % is provided it overrides and is reused for every cast/schedule;
        % otherwise each cast uses its own stored latitude (falling back to the
        % default setting). Resolve into a per-cast variable (lat) so a value
        % taken from one cast never persists into later casts or schedules.
        if isempty(latitude)
            if isfield(RSK.dataArrays{scheduleId}(ndx), 'latitude') && ~isempty(RSK.dataArrays{scheduleId}(ndx).latitude)
                lat = RSK.dataArrays{scheduleId}(ndx).latitude;
            else
                lat = rsksettings.latitude;
            end
        else
            lat = latitude;
        end

        if strcmpi(seawaterLibrary,'TEOS-10')
            [N2,ST] = derive_N2_ST_TEOS10(S,T,SP,lat);
        else
            [N2,ST] = derive_N2_ST_SW(S,T,SP,lat);
        end

        RSK.dataArrays{scheduleId}(ndx).values(:,N2col) = N2;
        RSK.dataArrays{scheduleId}(ndx).values(:,STcol) = ST;
    end

    logentry = sprintf('Buoyancy frequency squared and stability%s derived using %s library.', scheduletag(RSK, scheduleId), seawaterLibrary);
    RSK = RSKappendtolog(RSK, logentry);
end

RSK = appendnanchannel(RSK, schedule_list, N2col);
RSK = appendnanchannel(RSK, schedule_list, STcol);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

%% Nested functions
function [N2,ST] = derive_N2_ST_TEOS10(S,T,SP,latitude)
    SA = gsw_SR_from_SP(S); % Assume SA ~= SR
    CT = gsw_CT_from_t(SA,T,SP);
    [N2_mid,p_mid] = gsw_Nsquared(SA,CT,SP,latitude);
    grav = gsw_grav(latitude,SP);
    N2 = interp_midpoints(p_mid, N2_mid, SP);
    ST = N2./grav;
end

function [N2,ST] = derive_N2_ST_SW(S,T,SP,latitude)
    [N2_mid,~,p_mid] = sw_bfrq(S,T,SP,latitude);
    z = sw_dpth(SP,latitude);
    grav = sw_g(latitude,z);
    N2 = interp_midpoints(p_mid, N2_mid, SP);
    ST = N2./grav;
end

function v = interp_midpoints(p_mid, v_mid, SP)
% Interpolate midpoint values back to sample positions. Duplicate midpoint
% pressures (from repeated pressure readings, typically NaN/Inf at surface)
% are removed before interpolation since interp1 requires unique points.
    [~, uIdx] = unique(p_mid, 'first');
    dupMask = true(size(p_mid));
    dupMask(uIdx) = false;
    if any(dupMask)
        p_mid(dupMask) = [];
        v_mid(dupMask) = [];
    end
    v = interp1(p_mid, v_mid, SP, 'linear', 'extrap');
end

end
