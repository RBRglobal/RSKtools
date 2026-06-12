function col = o2channelindex(RSK, kind)

% o2channelindex - Locate the dissolved-O2 'concentration' or 'saturation'
% channel column robustly, without relying on shortName.
%
% Syntax: col = o2channelindex(RSK, kind)
%
% Inputs:
%    RSK  - RSK structure.
%    kind - 'concentration' or 'saturation'.
%
% Outputs:
%    col  - Scalar column index of the matching channel, or [] if none is
%           present. If several channels match, the first (lowest index)
%           is returned.
%
% Identification is layered so it survives instrument/firmware changes:
%   1. Primary - the descriptive database name (RSK.channels.dbLongName,
%      preserved from the file when read), e.g. 'Dissolved O2 concentration'
%      / 'Dissolved O2 saturation'.
%   2. Fallback (older files whose name carries no concentration/saturation
%      descriptor) - the physical unit class: saturation is the
%      dimensionless '%'; concentration is an amount-per-volume unit
%      (umol/l, ml/l, mg/l), normalised for the micro sign (U+00B5 / U+03BC
%      -> 'u') and case.
%
% shortName is deliberately NOT used to identify the quantity: it is
% instrument-specific (the same channel appears as doxy36, doxy27, doxy13
% or ddox00 across files and toolboxes), so a hardcoded shortName would not
% even match the current test fixtures, let alone future instruments.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com

    kind = lower(kind);
    concUnits = {'umol/l', 'ml/l', 'mg/l'};
    col = [];

    for i = 1:numel(RSK.channels)
        ch = RSK.channels(i);

        db = '';
        if isfield(ch, 'dbLongName') && ~isempty(ch.dbLongName)
            db = ch.dbLongName;
        end
        ln = ch.longName;
        name = lower([db ' ' ln]);

        % Must be a dissolved-oxygen channel.
        isO2 = contains(name, 'dissolved') || contains(name, 'oxygen') ...
               || contains(name, 'o2') || any(double([db ln]) == 8322);
        if ~isO2
            continue
        end

        if contains(name, 'concentration') || contains(name, 'saturation')
            % Primary: the preserved descriptive name says which it is.
            isMatch = contains(name, kind);
        else
            % Fallback: classify by physical unit (normalise micro sign/case).
            u = lower(strtrim(ch.units));
            u = strrep(u, char(181), 'u');   % micro sign U+00B5
            u = strrep(u, char(956), 'u');   % greek small mu U+03BC
            if strcmp(kind, 'saturation')
                isMatch = strcmp(u, '%');
            else
                isMatch = ismember(u, concUnits);
            end
        end

        if isMatch
            col = i;
            return
        end
    end
end
