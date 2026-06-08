function [RSK, SPcol] = getseapressure(RSK)

%GETSEAPRESSURE - Ensure a populated Sea Pressure channel and return its index.
%
% Syntax:  [RSK, SPcol] = GETSEAPRESSURE(RSK)
%
% Dependency guard for functions that need sea pressure. Sea pressure is
% trivially derivable from pressure, so:
%   - if the Sea Pressure channel is ABSENT, it is auto-derived via
%     RSKderiveseapressure (default atmospheric pressure) and a warning is
%     issued so the assumed atmospheric pressure is visible;
%   - if the Sea Pressure channel EXISTS but is entirely NaN (e.g. a
%     pre-created, not-yet-derived column on v3.0.0+ files), an error is
%     raised rather than silently overwriting it;
%   - otherwise the existing column index is returned.
%
% Mirrors the sea-pressure branch of the pyRSKtools RSK.requireseapressure
% helper.
%
% Inputs:
%    RSK - Structure containing the logger metadata and data.
%
% Outputs:
%    RSK - RSK structure containing the sea pressure data
%
%    SPcol - Channel index for sea pressure.
%
% See also: channelallnan, requiresalinity, RSKderiveseapressure.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-05-29

if ~ismember(lower('Sea Pressure'), lower({RSK.channels.longName}))
    % Sea Pressure absent: auto-derive (default atmospheric pressure) and warn.
    RSKwarning(['Sea Pressure channel not found; deriving it automatically via ' ...
        'RSKderiveseapressure using the default atmospheric pressure. Call ' ...
        'RSKderiveseapressure(RSK, ''patm'', ...) first to control the ' ...
        'atmospheric pressure.'])
    RSK = RSKderiveseapressure(RSK);
elseif channelallnan(RSK, 'Sea Pressure')
    % Sea Pressure present but entirely NaN: data problem, do not overwrite.
    RSKerror(['Sea Pressure channel exists but is entirely NaN. Run ' ...
        'RSKderiveseapressure(RSK) to populate it (optionally with ''patm''), ' ...
        'or verify the file contains valid pressure data.'])
end

SPcol = getchannelindex(RSK, 'Sea Pressure');

end