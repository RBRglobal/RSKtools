function offsetms = readoffsetfromutcms(RSK, overridehours)

% READOFFSETFROMUTCMS - Return milliseconds to add to stored timestamps to get true UTC.
%
% Syntax:  [offsetms] = READOFFSETFROMUTCMS(RSK, [OVERRIDEHOURS])
%
% RBR instruments store timestamps in local time when OFFSET_FROM_UTC is
% non-zero. If OFFSET_FROM_UTC = -4 (instrument set to EDT = UTC-4), the
% stored timestamps are 4 hours behind UTC, so the correction is
% +4 h = +14400000 ms. Resolution order: the explicit overridehours
% argument, then the parameterKeys entry with key 'OFFSET_FROM_UTC', then
% a direct query of the setting table, otherwise 0.
%
% Inputs:
%    [Required] - RSK - Structure containing the logger metadata.
%
%    [Optional] - overridehours - Use this value instead of auto-detecting.
%                       Follows the OFFSET_FROM_UTC sign convention
%                       (negative = west of UTC).
%
% Outputs:
%    offsetms - Milliseconds to add to stored timestamps to get true UTC
%               milliseconds.
%
% See also: RSKderiveseapressure, getatmosphericpressure.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-11

if nargin >= 2 && ~isempty(overridehours)
    raw = double(overridehours);
else
    raw = NaN;
    if isfield(RSK, 'parameterKeys') && ~isempty(RSK.parameterKeys)
        keyrow = find(strcmpi({RSK.parameterKeys.key}, 'OFFSET_FROM_UTC'), 1);
        if ~isempty(keyrow)
            raw = str2double(RSK.parameterKeys(keyrow).value);
        end
    end
    if isnan(raw)
        % Fall back to a direct query of the setting table (v3 files
        % opened without parameterKeys populated).
        try
            tables = doSelect(RSK, ['SELECT name FROM sqlite_master '...
                                    'WHERE type="table" AND name="setting"']);
            if ~isempty(tables)
                row = doSelect(RSK, ['SELECT value FROM setting '...
                                     'WHERE key="OFFSET_FROM_UTC" LIMIT 1']);
                if ~isempty(row)
                    raw = str2double(row(1).value);
                end
            end
        catch
        end
    end
    if isnan(raw)
        offsetms = 0;
        return
    end
end

% UTC = local - OFFSET_FROM_UTC, so the correction is -OFFSET_FROM_UTC hours.
offsetms = round(-raw * 3600000);

end
