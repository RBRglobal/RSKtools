function [ts_utc_ms, p_dbar] = parsebarometercsv(path, hints, sourceTzOffsetHours)

% parsebarometercsv - Parse a barometer CSV into UTC ms + dbar column vectors.
%
% Syntax:  [ts_utc_ms, p_dbar] = parsebarometercsv(path, [hints], [sourceTzOffsetHours])
%
% Mirrors pyRSKtools' _parse_barometer_csv (Ruskin's CsvBarometerReader):
%
%   - Header detection: the first field of row 0 is a data row when it parses
%     as a number or as a timestamp; otherwise row 0 is a header. Overridable
%     via hints.hasHeader.
%   - Columns: with a header, the time column matches (case-insensitive)
%     timestamp/time/datetime and the pressure column matches
%     pressure/value/pres000; unmatched names fall back to positional
%     (time -> 1, pressure -> 2). Without a header, columns are positional.
%   - Units: precedence is hints.pressureUnits -> a token-bounded unit keyword
%     in the pressure column's header -> magnitude of the first pressure value
%     (<2 bar, <12 dbar, <20 psi, >=20 kPa). Factors to dbar: bar x10, dbar x1,
%     kPa x0.1, psi x0.6894757.
%   - Timestamps: epoch numbers (>=10 digits, optional leading '-':
%     >9999999999 -> ms else s*1000) or flexible ISO 8601
%     (yyyy-MM-dd[T or space]HH:mm:ss[.fraction<=9][Z|+/-HH:MM], naive -> UTC).
%     hints.timeFormat (a datetime input format) overrides the ISO path.
%
% Inputs:
%    [Required] - path - Path to the CSV file.
%
%    [Optional] - hints - Struct with any of the fields:
%                   hasHeader      - logical, true = first row is header.
%                   timeFormat     - char, datetime() input format applied to
%                                    non-numeric timestamp fields.
%                   pressureUnits  - char, one of 'bar'/'dbar'/'kpa'/'psi'
%                                    (case-insensitive).
%
%    [Optional] - sourceTzOffsetHours - scalar, OFFSET_FROM_UTC convention
%                   (hours east of UTC, negative west). Applied ONLY to naive
%                   timestamps (no explicit zone in the string); epoch numbers
%                   and explicit-offset timestamps are unaffected.
%
% Outputs:
%    ts_utc_ms - Column vector of UTC milliseconds (double, exact).
%    p_dbar    - Column vector of atmospheric pressure in dbar.
%
% See also: RSKimportbarometer.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-07-09

if nargin < 2 || isempty(hints)
    hints = struct();
end
if nargin < 3
    sourceTzOffsetHours = [];
end

% Conversion factors to dbar -- mirrors Ruskin's CsvBarometerReader.PressureUnit.
unitKeys     = {'bar', 'dbar', 'kpa', 'psi'};
unitFactors  = [10.0,  1.0,    0.1,   0.6894757];

% Header-token scan order mirrors Ruskin's PressureUnit.fromHeader: 'kpa' and
% 'dbar' are checked before 'bar' so e.g. 'pressure_dbar' resolves to dbar.
tokenOrder = {'kpa', 'psi', 'dbar', 'bar'};

timeColNames     = {'timestamp', 'time', 'datetime'};
pressureColNames = {'pressure', 'value', 'pres000'};

% --- Pressure-units hint, validated up front (Ruskin's unitOverride) ---
factor = [];
if isfield(hints, 'pressureUnits') && ~isempty(hints.pressureUnits)
    unitKey = lower(hints.pressureUnits);
    idx = find(strcmp(unitKeys, unitKey), 1);
    if isempty(idx)
        RSKerror(['Unknown pressureUnits hint ''' hints.pressureUnits '''. ' ...
                  'Valid units: ''bar'', ''dbar'', ''kpa'', ''psi''.']);
    end
    factor = unitFactors(idx);
end

if isfield(hints, 'timeFormat') && ~isempty(hints.timeFormat)
    timeFormatHint = hints.timeFormat;
else
    timeFormatHint = '';
end

% --- Read all rows as raw text fields (no type coercion) ---
rows = readcsvrows(path);
if isempty(rows)
    RSKerror(['CSV file is empty: ' path]);
end

% --- Header detection (Ruskin's detectHeader) ---
if isfield(hints, 'hasHeader') && ~isempty(hints.hasHeader)
    hasHeader = logical(hints.hasHeader);
else
    if isempty(rows{1})
        firstField = '';
    else
        firstField = strtrim(rows{1}{1});
    end
    if isempty(firstField)
        hasHeader = false;  % blank first line -> not a header
    elseif ~isnan(str2doublestrict(firstField))
        hasHeader = false;  % numeric -> data row
    else
        % timestamp -> data row, else plain text -> header
        ok = true;
        try
            parsetimestampms(firstField, timeFormatHint, sourceTzOffsetHours);
        catch
            ok = false;
        end
        hasHeader = ~ok;
    end
end

% --- Column resolution: named when a header is present, else positional ---
timeCol = 1;
pressureCol = 2;
headerUnit = '';
if hasHeader
    headers = cellfun(@strtrim, rows{1}, 'UniformOutput', false);
    timeCol = findcolumn(headers, timeColNames, 1);
    pressureCol = findcolumn(headers, pressureColNames, 2);
    if pressureCol <= numel(headers)
        headerUnit = tokenunit(headers{pressureCol}, tokenOrder);
    end
    body = rows(2:end);
    firstBodyRowNum = 2;
else
    body = rows;
    firstBodyRowNum = 1;
end

ts_list = [];
p_list = [];
n = numel(body);
ts_list = zeros(n, 1);
p_list = zeros(n, 1);
count = 0;

for k = 1:n
    row = body{k};
    rowNum = firstBodyRowNum + k - 1;

    % Skip empty lines (Ruskin's CSV format ignores empty lines).
    if isempty(row) || (numel(row) == 1 && isempty(strtrim(row{1})))
        continue
    end

    if numel(row) < max(timeCol, pressureCol)
        RSKerror(sprintf('Row %d of %s has %d field(s); expected at least %d', ...
                 rowNum, path, numel(row), max(timeCol, pressureCol)));
    end

    rawP = strtrim(row{pressureCol});
    pVal = str2doublestrict(rawP);
    if isnan(pVal)
        RSKerror(sprintf('Cannot parse pressure value ''%s'' (row %d) in %s', ...
                 rawP, rowNum, path));
    end

    if isempty(factor)
        % First data row: resolve the unit once -- header token if present,
        % else magnitude of this first pressure value.
        if ~isempty(headerUnit)
            factor = unitFactors(strcmp(unitKeys, headerUnit));
        else
            absP = abs(pVal);
            if absP < 2
                factor = unitFactors(strcmp(unitKeys, 'bar'));
            elseif absP < 12
                factor = unitFactors(strcmp(unitKeys, 'dbar'));
            elseif absP < 20
                factor = unitFactors(strcmp(unitKeys, 'psi'));
            else
                factor = unitFactors(strcmp(unitKeys, 'kpa'));
            end
        end
    end

    rawTs = strtrim(row{timeCol});
    try
        tsMs = parsetimestampms(rawTs, timeFormatHint, sourceTzOffsetHours);
    catch ME
        RSKerror(sprintf('Cannot parse timestamp ''%s'' (row %d) in %s: %s', ...
                 rawTs, rowNum, path, ME.message));
    end

    count = count + 1;
    ts_list(count) = tsMs;
    p_list(count) = pVal * factor;
end

if count == 0
    RSKerror(['CSV file contains no data rows: ' path]);
end

ts_utc_ms = ts_list(1:count);
p_dbar = p_list(1:count);

end


%% ------------------------------------------------------------------------
function rows = readcsvrows(path)
    % Read a CSV file into a cell array of rows, each row a cell array of
    % trimmed-of-nothing field strings. Uses MATLAB's textscan with comma
    % delimiter; preserves field text verbatim (no numeric coercion).
    fid = fopen(path, 'r');
    if fid < 0
        RSKerror(['Cannot open CSV file: ' path]);
    end
    cleaner = onCleanup(@() fclose(fid));
    rows = {};
    while true
        line = fgetl(fid);
        if ~ischar(line)
            break
        end
        % Strip a trailing CR (CRLF files read under text mode on some
        % platforms still leave \r when opened binary-ish).
        if ~isempty(line) && line(end) == sprintf('\r')
            line = line(1:end-1);
        end
        rows{end+1, 1} = splitcsvline(line); %#ok<AGROW>
    end
end


%% ------------------------------------------------------------------------
function fields = splitcsvline(line)
    % Split a single CSV line on commas. Barometer CSVs are simple (no quoted
    % commas in the timestamp/pressure columns), matching Ruskin's reader which
    % uses a plain comma split for these two-column files.
    if isempty(line)
        fields = {};
        return
    end
    fields = strsplit(line, ',', 'CollapseDelimiters', false);
end


%% ------------------------------------------------------------------------
function idx = findcolumn(headers, candidates, defaultIdx)
    % Index of the first header equal (case-insensitive) to any candidate, in
    % candidate-priority order; defaultIdx when nothing matches.
    for c = 1:numel(candidates)
        for i = 1:numel(headers)
            if strcmpi(strtrim(headers{i}), candidates{c})
                idx = i;
                return
            end
        end
    end
    idx = defaultIdx;
end


%% ------------------------------------------------------------------------
function token = tokenunit(headerText, tokenOrder)
    % Detect a pressure unit from a column-header string, mirroring Ruskin's
    % PressureUnit.fromHeader. The unit keyword must appear as a standalone
    % token -- the characters on both sides (if any) must be non-letters -- so
    % 'barometric_pressure' does NOT match 'bar' while 'pressure_dbar' matches
    % 'dbar'. Returns '' when no unit keyword is found.
    token = '';
    lowerH = lower(headerText);
    nH = numel(lowerH);
    for t = 1:numel(tokenOrder)
        tok = tokenOrder{t};
        nT = numel(tok);
        start = strfind(lowerH, tok);
        for s = start
            leftOk = (s == 1) || ~isletter(lowerH(s-1));
            endPos = s + nT - 1;
            rightOk = (endPos == nH) || ~isletter(lowerH(endPos+1));
            if leftOk && rightOk
                token = tok;
                return
            end
        end
    end
end


%% ------------------------------------------------------------------------
function tf = isnumerictimestamp(value)
    % True when value is an epoch timestamp per Ruskin's isNumeric: at least 10
    % characters, all digits, with an optional leading '-'.
    if numel(value) < 10
        tf = false;
        return
    end
    if value(1) == '-'
        digits = value(2:end);
    else
        digits = value;
    end
    tf = ~isempty(digits) && all(digits >= '0' & digits <= '9');
end


%% ------------------------------------------------------------------------
function ms = parsetimestampms(value, timeFormatHint, defaultTzOffsetHours)
    % Parse one CSV timestamp field into epoch UTC milliseconds, mirroring
    % Ruskin's CsvBarometerReader.parseTimestamp. A field with no explicit
    % timezone is interpreted in the source timezone (defaultTzOffsetHours,
    % OFFSET_FROM_UTC convention) when supplied, otherwise UTC.
    if nargin < 3
        defaultTzOffsetHours = [];
    end
    trimmed = strtrim(value);

    if isnumerictimestamp(trimmed)
        numeric = str2double(trimmed);
        if numeric > 9999999999
            ms = numeric;            % already milliseconds
        else
            ms = numeric * 1000;     % seconds -> ms
        end
        return
    end

    EPOCH = datetime(1970,1,1,0,0,0,'TimeZone','UTC');

    if ~isempty(timeFormatHint)
        % Hint is a datetime() input format applied to non-numeric fields. The
        % parsed value is naive; treat as UTC (matches Ruskin's naive->UTC).
        try
            dt = datetime(trimmed, 'InputFormat', timeFormatHint, 'TimeZone', 'UTC');
            % Format-hinted values are naive; shift by the source offset if given.
            if ~isempty(defaultTzOffsetHours)
                dt = dt - minutes(defaultTzOffsetHours * 60);
            end
        catch
            dt = NaT;
        end
        if isnat(dt)
            error('Timestamp ''%s'' does not match timeFormat ''%s''.', value, timeFormatHint);
        end
    else
        dt = parseisotimestamp(trimmed, defaultTzOffsetHours);
        if isnat(dt)
            error(['Timestamp ''' value ''' is neither an epoch number nor ' ...
                   'ISO 8601 (yyyy-MM-dd[T ]HH:mm:ss[.fffffffff][+/-HH:MM|Z])']);
        end
    end

    ms = round(milliseconds(dt - EPOCH));
end


%% ------------------------------------------------------------------------
function dt = parseisotimestamp(str, defaultTzOffsetHours)
    % Flexible ISO 8601, mirroring Ruskin's FLEXIBLE_DATETIME formatter:
    % yyyy-MM-dd + ('T' or ' ') + HH:mm:ss + optional .fraction (1-9 digits) +
    % optional offset (+/-HH:MM or Z). A string with an explicit offset uses it;
    % a naive string uses defaultTzOffsetHours (OFFSET_FROM_UTC convention) when
    % given, otherwise UTC. Slash dates are NOT supported; NaT on no match.
    if nargin < 2
        defaultTzOffsetHours = [];
    end
    dt = NaT('TimeZone', 'UTC');

    pat = '^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(\.\d{1,9})?(Z|[+-]\d{2}:\d{2})?$';
    tok = regexp(str, pat, 'tokens', 'once');
    if isempty(tok)
        return
    end

    yr  = str2double(tok{1});
    mo  = str2double(tok{2});
    dy  = str2double(tok{3});
    hh  = str2double(tok{4});
    mm  = str2double(tok{5});
    ss  = str2double(tok{6});

    fracSec = 0;
    if ~isempty(tok{7})
        % tok{7} includes the leading '.'; convert ".694000" -> 0.694 s.
        fracStr = tok{7}(2:end);
        fracSec = str2double(['0.' fracStr]);
    end

    offsetStr = tok{8};
    if isempty(offsetStr)
        % No explicit tz: interpret in the source timezone when an offset was
        % supplied (hours east of UTC, negative west), otherwise UTC.
        tz = 'UTC';
        if ~isempty(defaultTzOffsetHours)
            offsetMinutes = defaultTzOffsetHours * 60;
        else
            offsetMinutes = 0;
        end
    elseif strcmp(offsetStr, 'Z')
        tz = 'UTC';
        offsetMinutes = 0;
    else
        % +/-HH:MM offset. datetime is built in UTC then shifted by -offset.
        sgn = 1;
        if offsetStr(1) == '-'
            sgn = -1;
        end
        offH = str2double(offsetStr(2:3));
        offM = str2double(offsetStr(5:6));
        offsetMinutes = sgn * (offH * 60 + offM);
        tz = 'UTC';
    end

    try
        dt = datetime(yr, mo, dy, hh, mm, ss + fracSec, 'TimeZone', tz);
    catch
        dt = NaT('TimeZone', 'UTC');
        return
    end
    % Apply the explicit offset: a local time of T at +HH:MM equals UTC T-offset.
    if offsetMinutes ~= 0
        dt = dt - minutes(offsetMinutes);
    end
end


%% ------------------------------------------------------------------------
function val = str2doublestrict(s)
    % str2double that rejects strings MATLAB would loosely accept as numbers
    % (e.g. 'Inf', 'NaN', leading/trailing junk after a valid prefix). Mirrors
    % Python float() semantics closely enough for header detection and pressure
    % parsing: returns NaN for non-numeric input. Plain numeric strings (incl.
    % scientific notation and signs) parse normally.
    s = strtrim(s);
    if isempty(s)
        val = NaN;
        return
    end
    % Reject pure-alpha tokens fast (header text like 'pressure').
    if all(isletter(s) | s == '_')
        val = NaN;
        return
    end
    val = str2double(s);
end
