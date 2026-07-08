function pAtm = getatmosphericpressure(RSK)

% GETATMOSPHERICPRESSURE - Return the atmospheric pressure stored in RSK file.
%
% Syntax:  [pAtm] = GETATMOSPHERICPRESSURE(RSK)
%
% Uses the parameterKeys or parameters field to find the atmospheric
% pressure, if it is not there or there is no parameters field, it uses a  
% default value of 10.1325 dbar.
%
% Inputs:
%    RSK - Structure containing the logger metadata and data.
%
% Outputs:
%    pAtm - Atmospheric pressure in dbar.
%
% See also: RSKderiveseapressure.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2020-01-17

rsksettings = RSKsettings;

% Default unless a valid ATMOSPHERE parameter is found. Guard the parameterKeys
% path: a file may have parameterKeys with no ATMOSPHERE row (e.g. a barometer
% reference export with no deployment metadata), in which case indexing an
% empty match and calling str2double on it errored (RSKTOOLS-482).
pAtm = rsksettings.atmosphericPressure;

if isfield(RSK, 'parameterKeys') && ~isempty(RSK.parameterKeys)
    idx = find(strcmpi({RSK.parameterKeys.key}, 'ATMOSPHERE'), 1);
    if ~isempty(idx)
        val = str2double(RSK.parameterKeys(idx).value);
        if isscalar(val) && isfinite(val)
            pAtm = val;
        end
    end
elseif isfield(RSK, 'parameters') && ~isempty(RSK.parameters) && isfield(RSK.parameters, 'atmosphere')
    pAtm = RSK.parameters.atmosphere;
end

end
    