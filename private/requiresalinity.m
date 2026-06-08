function requiresalinity(RSK)

% requiresalinity - Require a populated Salinity channel for a derivation.
%
% Syntax:  requiresalinity(RSK)
%
% Validation guard for derive functions that depend on practical salinity.
% Salinity is a higher-order quantity (it requires conductivity, temperature
% and sea pressure), so it is never auto-derived here: if the Salinity
% channel is absent or entirely NaN, this throws an error instructing the
% caller to derive it explicitly first with RSKderivesalinity.
%
% On v3.0.0+ files the derived columns (salinity, sea pressure, ...) are
% pre-created as all-NaN until derived, so "present but all-NaN" is the
% normal not-yet-derived state and is treated the same as absent.
%
% Mirrors the salinity branch of the pyRSKtools RSK.requiresalinity helper.
%
% Inputs:
%    RSK - Structure containing the logger metadata and data.
%
% See also: channelallnan, getseapressure, RSKderivesalinity.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-05-29

if ~ismember(lower('Salinity'), lower({RSK.channels.longName})) || channelallnan(RSK, 'Salinity')
    RSKerror(['Salinity channel is missing or entirely NaN. Run RSKderivesalinity ' ...
        'first (it requires conductivity and temperature), or verify the data.'])
end

end
