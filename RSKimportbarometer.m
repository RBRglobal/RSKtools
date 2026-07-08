function RSK = RSKimportbarometer(RSK, source, varargin)

% RSKimportbarometer - Import a barometer source and attach it to an RSK.
%
% Syntax:  [RSK] = RSKimportbarometer(RSK, source, [OPTIONS])
%
% Imports an atmospheric-pressure (barometer) series from one of four source
% shapes and interpolates it onto the marine RSK's sample timestamps, so that
% RSKderiveseapressure (called without patm) subtracts it to give a barometer-
% corrected sea pressure. Marine samples outside the barometer's time range are
% filled with the nearest barometer reading, held constant. A source that does
% not overlap the marine range at all is rejected (the function errors and
% nothing is attached).
%
% Only one barometer can be attached at a time -- call RSKremovebarometer before
% importing a different one. The correction is applied to a single schedule: the
% first one with pressure samples (a warning names it when the file has other
% pressure-bearing schedules).
%
% Eligible files are schema >=3.2.0, or 2.18.2/2.19.0 with dbType
% full/live/EPdesktop. The correction is attached in memory; persist it with
% RSK2RSKFULL, or RSK2RSK for a v2 file.
%
% Inputs:
%    [Required] - RSK    - Marine RSK structure (opened + read with RSKopen /
%                          RSKreaddata).
%
%               - source - One of:
%                   * char/string path ending in '.csv' (auto-detected
%                     parsing, overridable via csvHints).
%                   * char/string path ending in '.rsk' (opened via RSKopen;
%                     its first measured pressure channel is used as the
%                     barometer).
%                   * a channel longName/shortName of THIS RSK (same-RSK
%                     source): the channel must be pressure-natured (shortName
%                     starting 'pres') and measured, not derived.
%                   * an Nx2 numeric matrix [utc_ms, dbar].
%
%    [Optional] - sourceSchedule      - Schedule label to read from a
%                          multi-schedule source (required when a source RSK
%                          has more than one schedule, or a same-RSK channel
%                          carries finite samples in more than one schedule).
%                          Default ''.
%
%               - sourceTzOffsetHours - Source UTC offset (OFFSET_FROM_UTC
%                          convention: hours east of UTC, negative west). For
%                          an RSK source, [] auto-detects the stored
%                          OFFSET_FROM_UTC; for a CSV source it sets the tz of
%                          naive timestamps ([] treats them as UTC). Timestamps
%                          with an explicit offset are unaffected. Default [].
%
%               - csvHints            - Struct of CSV parsing overrides with
%                          any of the fields hasHeader (logical), timeFormat
%                          (char), pressureUnits (char). Default empty struct.
%
% Outputs:
%    RSK - RSK with RSK.barometer / RSK.barometerData populated and the
%          atmospheric-pressure (pres002) channel added.
%
% Example:
%    rsk = RSKopen('deployment.rsk');
%    rsk = RSKreaddata(rsk);
%    rsk = RSKimportbarometer(rsk, 'barometer.rsk');
%    rsk = RSKderiveseapressure(rsk);   % applies the barometer per sample
%
% See also: RSKremovebarometer, RSKderiveseapressure, RSKopen.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-11

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addRequired(p, 'source');
addParameter(p, 'sourceSchedule', '', @(x) ischar(x) || isstring(x));
addParameter(p, 'sourceTzOffsetHours', [], @(x) isempty(x) || isnumeric(x));
addParameter(p, 'csvHints', struct(), @isstruct);
parse(p, RSK, source, varargin{:})

RSK = p.Results.RSK;
source = p.Results.source;
sourceSchedule = char(p.Results.sourceSchedule);
sourceTzOffsetHours = p.Results.sourceTzOffsetHours;
csvHints = p.Results.csvHints;

% Re-import blocked: a barometer is already attached.
if isfield(RSK, 'barometer') && ~isempty(RSK.barometer)
    RSKerror(['A barometer is already attached. Call RSKremovebarometer(RSK) ' ...
              'before importing another.']);
end

validatemarine(RSK);

% v2 (schema < 3.0.0, i.e. 2.18.2 full) is a single-schedule model with no
% channelGroups: the correction works in memory and on export RSK2RSK persists
% the pres002 column + the barometer/barometerData tables and bumps to 2.19.0.
% v3 gets the full sch_patm schedule + channelGroup family + separate sch_patm
% dataArray.
isV2 = comparesemver(RSK.dbInfo(1).version, '3.0.0') < 0;

% Compute the marine UTC offset once.  The marine timebase comes solely from
% the stored OFFSET_FROM_UTC (no override): RSKimportbarometer bakes
% barometerData.timestamp with this offset and RSKderiveseapressure re-derives
% the identical value to join on it, so the keys always round-trip.
marineOffsetMs = readoffsetfromutcms(RSK);

% Single-schedule scope: the correction applies to exactly ONE schedule --
% the first, in schedule order, with finite pressure samples.
correctedIdx = firstpressurescheduleindex(RSK);
if ~isempty(correctedIdx)
    others = false;
    for i = 1:numel(RSK.dataArrays)
        if i ~= correctedIdx && schedulehaspressure(RSK, RSK.dataArrays{i})
            others = true;
            break
        end
    end
    if others
        if isfield(RSK.schedules, 'label') && ~isempty(RSK.schedules(correctedIdx).label)
            correctedLabel = RSK.schedules(correctedIdx).label;
        else
            correctedLabel = 'the first pressure-bearing schedule';
        end
        RSKwarning(['Multiple pressure-bearing schedules found; only ''' ...
                    correctedLabel ''' is corrected (single-schedule scope). ' ...
                    'Other pressure schedules are left uncorrected.']);
    end
end

% --- Dispatch on source type ---
if isnumeric(source)
    % Nx2 matrix [utc_ms, dbar].
    if size(source, 2) ~= 2 || isempty(source)
        RSKerror(['Numeric barometer source must be a non-empty Nx2 matrix ' ...
                  '[utc_ms, dbar].']);
    end
    sourceTsUtcMs = source(:, 1);
    sourcePDbar = source(:, 2);
    serialId = '';
    name = '';
    sourceFile = '';

elseif (ischar(source) || isstring(source)) && endswithci(char(source), '.csv')
    sourceFile = char(source);
    [sourceTsUtcMs, sourcePDbar] = parsebarometercsv(sourceFile, csvHints, sourceTzOffsetHours);
    serialId = '';
    [~, nm, ext] = fileparts(sourceFile);
    name = [nm ext];   % e.g. 'barometer-partial.csv'

elseif (ischar(source) || isstring(source)) && endswithci(char(source), '.rsk')
    [sourceTsUtcMs, sourcePDbar, serialId, name, sourceFile] = ...
        resolversksource(char(source), sourceSchedule, sourceTzOffsetHours);

elseif (ischar(source) || isstring(source)) && ...
        any(strcmp(char(source), {RSK.channels.longName})) || ...
       (ischar(source) || isstring(source)) && ...
        any(strcmp(char(source), {RSK.channels.shortName}))
    % Same-RSK channel source.
    [sourceTsUtcMs, sourcePDbar, serialId, name, sourceFile] = ...
        resolvesamersksource(RSK, char(source), sourceSchedule, marineOffsetMs);

else
    RSKerror(['Unsupported barometer source: expected a path ending in ' ...
              '''.csv'' or ''.rsk'', a channel longName/shortName of this ' ...
              'RSK, or an Nx2 numeric matrix [utc_ms, dbar].']);
end

% Force column vectors of doubles.
sourceTsUtcMs = double(sourceTsUtcMs(:));
sourcePDbar = double(sourcePDbar(:));

% --- Interpolate the source onto the corrected schedule's UTC ms ---
[bdataTsMs, bdataPressure] = buildbarometerdata(RSK, sourceTsUtcMs, ...
    sourcePDbar, marineOffsetMs, correctedIdx);

% --- Reject a source that does not overlap the marine data at all ---
% Ruskin (RSK-14007, clarified 2026-06-15): when the barometer's time range
% does not intersect the marine range, the correction is rejected outright --
% there is no import. Ruskin no longer writes CORRECTED/UNCORRECTED region
% rows, so none are emitted here either.
if ~isempty(correctedIdx)
    correctedNativeMs = round(datenum2rsktime(RSK.dataArrays{correctedIdx}.tstamp(:)));
    marineMinUtcMs = min(correctedNativeMs) + marineOffsetMs;
    marineMaxUtcMs = max(correctedNativeMs) + marineOffsetMs;

    overlapMinUtcMs = max(marineMinUtcMs, min(sourceTsUtcMs));
    overlapMaxUtcMs = min(marineMaxUtcMs, max(sourceTsUtcMs));

    if overlapMinUtcMs >= overlapMaxUtcMs
        RSKerror(['Barometer data does not overlap the marine data; ' ...
                  'no barometer was imported.']);
    end
end

% --- pres002 channel row ('Atmospheric pressure', dbar, measured) ---
hasPres002 = any(strcmp({RSK.channels.shortName}, 'pres002'));
if ~hasPres002
    nextChannelId = max([RSK.channels.channelID]) + 1;
    RSK = appendatmpreschannel(RSK, nextChannelId);
else
    nextChannelId = RSK.channels(strcmp({RSK.channels.shortName}, 'pres002')).channelID;
end

if isV2
    % v2 single-schedule model: the applied patm lives as the
    % 'Atmospheric pressure' (pres002) column on the lone data array. No
    % separate sch_patm schedule/dataArray (EPdesktop has nowhere for one).
    if ~isempty(correctedIdx)
        RSK = applyv2patmcolumn(RSK, correctedIdx, marineOffsetMs, bdataTsMs, bdataPressure);
    end
end

% --- instrumentChannel row for pres002 ---
hasIc = any([RSK.instrumentChannels.channelID] == nextChannelId);
if ~hasIc
    existingOrders = [RSK.instrumentChannels.channelOrder];
    nextOrder = max(existingOrders) + 1;
    nIc = numel(RSK.instrumentChannels);
    RSK.instrumentChannels(nIc+1).instrumentID = RSK.instruments.instrumentID;
    RSK.instrumentChannels(nIc+1).channelID = nextChannelId;
    RSK.instrumentChannels(nIc+1).channelOrder = nextOrder;
    RSK.instrumentChannels(nIc+1).channelStatus = 0;
    % Keep the unfiltered copy (used by RSKreaddata column mapping) in sync.
    if isfield(RSK, 'instrumentChannels_unfiltered')
        nU = numel(RSK.instrumentChannels_unfiltered);
        RSK.instrumentChannels_unfiltered(nU+1) = RSK.instrumentChannels(nIc+1);
    end
end

% --- sch_patm Schedule + ContinuousInfo + channelGroup family (v3 only) ---
if ~isV2 && ~any(strcmp({RSK.schedules.label}, 'sch_patm'))
    newScheduleId = max([RSK.schedules.scheduleID]) + 1;

    % samplingPeriod comes from the corrected schedule.
    primarySamplingPeriod = 250;
    if ~isempty(correctedIdx) && isfield(RSK, 'continuous') && ~isempty(RSK.continuous)
        ci = RSK.continuous([RSK.continuous.scheduleId] == RSK.schedules(correctedIdx).scheduleID);
        if ~isempty(ci)
            primarySamplingPeriod = ci(1).samplingPeriod;
        end
    end

    existingGate = 'time';
    if ~isempty(RSK.schedules)
        existingGate = RSK.schedules(1).gate;
    end

    nSch = numel(RSK.schedules);
    RSK.schedules(nSch+1).scheduleID = newScheduleId;
    RSK.schedules(nSch+1).instrumentID = RSK.instruments.instrumentID;
    RSK.schedules(nSch+1).mode = 'continuous';
    RSK.schedules(nSch+1).gate = existingGate;
    RSK.schedules(nSch+1).label = 'sch_patm';

    % ContinuousInfo row (RSK.continuous: id, scheduleId, samplingPeriod, castDetection).
    if isfield(RSK, 'continuous') && ~isempty(RSK.continuous)
        newContinuousId = max([RSK.continuous.id]) + 1;
        nCont = numel(RSK.continuous);
        RSK.continuous(nCont+1).id = newContinuousId;
        RSK.continuous(nCont+1).scheduleId = newScheduleId;
        RSK.continuous(nCont+1).samplingPeriod = primarySamplingPeriod;
        if isfield(RSK.continuous, 'castDetection')
            RSK.continuous(nCont+1).castDetection = RSK.continuous(1).castDetection;
        end
    end

    RSK.scheduleNumber = numel(RSK.schedules);

    % channelGroup family: gr_patm -> the pres002 instrumentChannel row;
    % sch_patm -> gr_patm. FK targets are instrumentChannel row id (1-based)
    % and channelGroup row id.
    if isfield(RSK, 'channelGroups') && ~isempty(RSK.channelGroups)
        nextCgId = max([RSK.channelGroups.id]) + 1;
    else
        nextCgId = 1;
    end
    nCg = numel(RSK.channelGroups);
    RSK.channelGroups(nCg+1).id = nextCgId;
    RSK.channelGroups(nCg+1).label = 'gr_patm';

    pres002IcRowId = numel(RSK.instrumentChannels);  % the row we just appended
    if isfield(RSK, 'channelGroupChannels') && ~isempty(RSK.channelGroupChannels)
        nextCgcId = max([RSK.channelGroupChannels.id]) + 1;
    else
        nextCgcId = 1;
    end
    nCgc = numel(RSK.channelGroupChannels);
    RSK.channelGroupChannels(nCgc+1).id = nextCgcId;
    RSK.channelGroupChannels(nCgc+1).channelGroupId = nextCgId;
    RSK.channelGroupChannels(nCgc+1).instrumentChannelId = pres002IcRowId;

    if isfield(RSK, 'scheduleChannelGroups') && ~isempty(RSK.scheduleChannelGroups)
        nextScgId = max([RSK.scheduleChannelGroups.id]) + 1;
    else
        nextScgId = 1;
    end
    nScg = numel(RSK.scheduleChannelGroups);
    RSK.scheduleChannelGroups(nScg+1).id = nextScgId;
    RSK.scheduleChannelGroups(nScg+1).scheduleId = newScheduleId;
    RSK.scheduleChannelGroups(nScg+1).channelGroupId = nextCgId;

    % --- sch_patm data array (partial denormalisation) ---
    RSK = buildschpatmdataarray(RSK, correctedIdx, newScheduleId, ...
        marineOffsetMs, bdataTsMs, bdataPressure);
end

% --- Populate barometer / barometerData ---
RSK.barometer = struct('id', 1, ...
                       'serialId', serialId, ...
                       'name', name, ...
                       'sourceFile', sourceFile, ...
                       'importTimestamp', round(posixtime(datetime('now', 'TimeZone', 'UTC')) * 1000));
RSK.barometerData = struct('tstamp_ms', bdataTsMs(:), 'pressure', bdataPressure(:));

% Log entry.
if ~isempty(sourceFile)
    logsrc = sourceFile;
else
    logsrc = name;
end
if isempty(logsrc)
    logsrc = 'matrix source';
end
RSK = RSKappendtolog(RSK, ['Barometer imported from ' logsrc]);

% Sync RSK.data snapshot at exit (Option D).
if ~isempty(RSK.dataArrays)
    RSK.data = RSK.dataArrays{1};
end

end


%% ========================================================================
function validatemarine(RSK)
    % Validate the marine RSK can host an imported barometer. Eligible targets
    % are schema >=3.2.0 (any dbType) or the v2 Gen3 backport family (>=2.18.2
    % and <3.0.0) with dbType full/live/EPdesktop.
    ver = strtrim(RSK.dbInfo(1).version);
    parts = parseversion(ver);
    if ~isempty(parts) && comparesemverparts(parts, [3 2 0]) < 0
        if comparesemverparts(parts, [2 18 2]) >= 0 && comparesemverparts(parts, [3 0 0]) < 0
            % v2 Gen3 backport family: >=2.18.2 and <3.0.0
            dbtype = RSK.dbInfo(end).type;
            if ~any(strcmpi(dbtype, {'full', 'live', 'EPdesktop'}))
                RSKerror(['Marine RSK schema ' ver ' requires dbType ' ...
                          'full/live/EPdesktop (the Gen3 backport); got dbType ''' ...
                          dbtype '''.']);
            end
        elseif comparesemverparts(parts, [3 0 0]) >= 0
            RSKerror(['Marine RSK schema ' ver ' is not supported: 3.0.0/3.1.0 ' ...
                      'are RC-only schemas; no production files are supported.']);
        elseif parts(1) == 2
            RSKerror(['Marine RSK schema ' ver ' is not supported: the schema ' ...
                      'predates the Gen3 backport (2.18.2).']);
        else
            RSKerror(['Marine RSK schema must be >=3.2.0; got ' ver '.']);
        end
    end
    % Must have at least one pressure channel. Detect by the canonical longName
    % ('Pressure') so any instrument-native pressure shortName works -- e.g. the
    % Gen3 'pres26' on RBRsolo loggers. Keep the known shortNames as a fast path.
    pressureShortNames = {'pres000', 'pres001', 'pres002', 'pres08', 'pres24', 'pres26'};
    hasPressure = any(strcmpi({RSK.channels.longName}, 'Pressure')) || ...
                  any(ismember({RSK.channels.shortName}, pressureShortNames));
    if ~hasPressure
        RSKerror(['Marine RSK must contain at least one pressure channel ' ...
                  '(a channel with longName ''Pressure'', e.g. shortName ' ...
                  'pres000/pres24/pres26).']);
    end
end


%% ========================================================================
function idx = firstpressurescheduleindex(RSK)
    % Index into RSK.dataArrays of the first schedule with finite pressure
    % samples, or [].
    idx = [];
    for i = 1:numel(RSK.dataArrays)
        if schedulehaspressure(RSK, RSK.dataArrays{i})
            idx = i;
            return
        end
    end
end


%% ========================================================================
function tf = schedulehaspressure(RSK, dataArray)
    % True if dataArray carries actual (finite) pressure samples.
    tf = false;
    if isempty(dataArray)
        return
    end
    pcol = pressurecolumnindex(RSK);
    if isempty(pcol)
        return
    end
    vals = cat(1, dataArray(:).values);
    if size(vals, 2) < pcol
        return
    end
    tf = any(isfinite(vals(:, pcol)));
end


%% ========================================================================
function pcol = pressurecolumnindex(RSK)
    % Column index of the 'Pressure' (or 'BPR pressure') channel, or [].
    pcol = [];
    try
        pcol = getchannelindex(RSK, 'Pressure');
    catch
        try
            pcol = getchannelindex(RSK, 'BPR pressure');
        catch
            pcol = [];
        end
    end
end


%% ========================================================================
function [tsMs, pressure] = buildbarometerdata(RSK, sourceTsUtcMs, sourcePDbar, ...
                                                marineOffsetMs, correctedIdx)
    % Interpolate the source patm onto the corrected schedule's UTC ms.
    % Linear interior; tails held at the first/last source reading.
    tsMs = [];
    pressure = [];
    if isempty(correctedIdx)
        return
    end

    dataArray = RSK.dataArrays{correctedIdx};
    marineNativeMs = round(datenum2rsktime(cat(1, dataArray(:).tstamp)));
    marineUtcMs = marineNativeMs + marineOffsetMs;

    % Drop non-finite source samples (timestamp or pressure) before interp,
    % mirroring the RSK source paths -- tuple/CSV sources may carry NaNs and
    % interp1 requires finite sample points.
    ok = isfinite(sourceTsUtcMs) & isfinite(sourcePDbar);
    sourceTsUtcMs = sourceTsUtcMs(ok);
    sourcePDbar = sourcePDbar(ok);
    if isempty(sourceTsUtcMs)
        RSKerror('Barometer source has no finite samples to interpolate.');
    end

    if numel(sourceTsUtcMs) == 1
        % Single-sample source: every marine sample takes that value.
        applied = repmat(sourcePDbar(1), size(marineUtcMs));
    else
        % interp1 requires unique, sorted sample points. Source order is the
        % caller's; sort defensively and drop duplicate timestamps (keep first).
        [srcTs, order] = sort(sourceTsUtcMs);
        srcP = sourcePDbar(order);
        [srcTs, ia] = unique(srcTs, 'first');
        srcP = srcP(ia);
        if numel(srcTs) == 1
            applied = repmat(srcP(1), size(marineUtcMs));
        else
            applied = interp1(srcTs, srcP, marineUtcMs, 'linear');
            % Closest-hold tails: interp1 'linear' returns NaN outside the
            % source range; fill leading/trailing NaNs with the nearest reading.
            applied(marineUtcMs <= srcTs(1)) = srcP(1);
            applied(marineUtcMs >= srcTs(end)) = srcP(end);
        end
    end

    tsMs = marineUtcMs;
    pressure = applied;
end


%% ========================================================================
function [tsUtcMs, pDbar, serialId, name, sourceFile] = resolversksource( ...
        srcPath, sourceSchedule, sourceTzOffsetHours)
    % Resolve an external .rsk barometer source. Returns TRUE UTC ms.
    sourceFile = srcPath;
    srcRSK = RSKopen(srcPath);

    validatesourcersk(srcRSK);

    % Load source data with wide bounds (some fixtures, e.g. the Mensor
    % barometer, have NULL dataset startTime/endTime; the default epoch then
    % yields no data). 2000-01-01 .. 2100-01-01 spans any realistic series.
    srcRSK = RSKreaddata(srcRSK, 't1', datenum(2000,1,1), 't2', datenum(2100,1,1));

    % Pick the source channel: the FIRST channel in instrumentChannel order
    % whose shortName starts 'pres' and which is not derived. RSK.channels is
    % already ordered by channelOrder (the JOIN in readstandardtablesv300), so
    % a straight scan honours instrument order.
    pressureChIdx = [];
    for i = 1:numel(srcRSK.channels)
        ch = srcRSK.channels(i);
        isDer = 0;
        if isfield(ch, 'isDerived') && ~isempty(ch.isDerived)
            isDer = ch.isDerived;
        end
        if startswithci(ch.shortName, 'pres') && ~isDer
            pressureChIdx = i;
            break
        end
    end
    if isempty(pressureChIdx)
        RSKerror(['No non-derived pressure channel (shortName ''pres*'') found ' ...
                  'in source RSK ' srcPath '.']);
    end
    pressureCh = srcRSK.channels(pressureChIdx);

    % Select source schedule.
    schedIdx = 1;
    if ~isempty(sourceSchedule)
        matched = false;
        for i = 1:numel(srcRSK.schedules)
            if strcmp(srcRSK.schedules(i).label, sourceSchedule)
                schedIdx = i;
                matched = true;
                break
            end
        end
        if ~matched
            RSKerror(['sourceSchedule ''' sourceSchedule ''' not found in source RSK.']);
        end
    elseif srcRSK.scheduleNumber > 1
        RSKerror('Source RSK has multiple schedules; supply sourceSchedule explicitly.');
    end

    data = srcRSK.dataArrays{schedIdx};
    tsNativeMs = round(datenum2rsktime(cat(1, data(:).tstamp)));
    % The source channel's data column index, in this source RSK.
    srcPcol = getchannelindex(srcRSK, pressureCh.longName);
    vals = cat(1, data(:).values);
    pNative = vals(:, srcPcol);

    % Drop samples falling inside any EXCLUSION region of the source (native ms).
    [tsNativeMs, pNative] = applyexclusionmask(tsNativeMs, pNative, srcRSK);

    % TRUE UTC ms.
    utcCorrectionMs = readoffsetfromutcms(srcRSK, sourceTzOffsetHours);
    tsTrueUtcMs = tsNativeMs + utcCorrectionMs;

    % Drop NaN pressure samples.
    mask = ~isnan(pNative);
    tsTrueUtcMs = tsTrueUtcMs(mask);
    pNative = pNative(mask);
    if isempty(tsTrueUtcMs)
        RSKerror(['Source RSK pressure data is empty after EXCLUSION-region ' ...
                  'filtering and NaN removal.']);
    end

    serialId = num2str(srcRSK.instruments.serialID);
    name = srcRSK.instruments.model;
    if isempty(name)
        name = '';
    end
    tsUtcMs = tsTrueUtcMs;
    pDbar = pNative;
end


%% ========================================================================
function validatesourcersk(srcRSK)
    % Source eligibility: schema >=3.2.0 (any dbType), or the v2 Gen3 backport
    % family (>=2.18.2 and <3.0.0) with dbType full/live/EPdesktop.
    ver = strtrim(srcRSK.dbInfo(1).version);
    parts = parseversion(ver);
    if isempty(parts)
        RSKerror(['Source RSK schema version is missing or malformed (got ''' ...
                  ver '''); a barometer source must be schema >=3.2.0, or the ' ...
                  'v2 Gen3 backport (>=2.18.2 and <3.0.0) with dbType full/live/EPdesktop.']);
    end
    if comparesemverparts(parts, [3 2 0]) >= 0
        return
    end
    if comparesemverparts(parts, [2 18 2]) >= 0 && comparesemverparts(parts, [3 0 0]) < 0
        dbtype = lower(srcRSK.dbInfo(end).type);
        if any(strcmp(dbtype, {'full', 'live', 'epdesktop'}))
            return
        end
        RSKerror(['Source RSK schema ' ver ' requires dbType full/live/EPdesktop; ' ...
                  'got dbType ''' srcRSK.dbInfo(end).type '''.']);
    end
    RSKerror(['Source RSK schema ' ver ' is not an eligible barometer source; ' ...
              'supported sources are schema >=3.2.0 (any dbType) or the v2 Gen3 ' ...
              'backport (>=2.18.2 and <3.0.0) with dbType full/live/EPdesktop.']);
end


%% ========================================================================
function [tsUtcMs, pDbar, serialId, name, sourceFile] = resolvesamersksource( ...
        RSK, source, sourceSchedule, marineOffsetMs)
    % Resolve a same-RSK channel barometer source. The channel must be
    % pressure-natured (shortName starting 'pres') and measured (not derived).
    sourceFile = '';

    chIdx = find(strcmp({RSK.channels.longName}, source) | ...
                 strcmp({RSK.channels.shortName}, source), 1);
    if isempty(chIdx)
        RSKerror(['No channel named ''' source ''' in this RSK.']);
    end
    channel = RSK.channels(chIdx);

    isDer = 0;
    if isfield(channel, 'isDerived') && ~isempty(channel.isDerived)
        isDer = channel.isDerived;
    end
    if ~startswithci(channel.shortName, 'pres') || isDer
        RSKerror(['Channel ''' channel.longName ''' (shortName ''' ...
                  channel.shortName ''') is not an eligible same-RSK barometer ' ...
                  'source: it must be pressure-natured (shortName starting ' ...
                  '''pres'') and measured, not derived.']);
    end

    ccol = getchannelindex(RSK, channel.longName);

    % Schedules carrying the channel: a schedule carries it when its dataArray
    % has at least one finite sample in that column.
    carrying = [];
    for i = 1:numel(RSK.dataArrays)
        da = RSK.dataArrays{i};
        if isempty(da)
            continue
        end
        vals = cat(1, da(:).values);
        if size(vals, 2) >= ccol && any(isfinite(vals(:, ccol)))
            carrying(end+1) = i; %#ok<AGROW>
        end
    end

    if ~isempty(sourceSchedule)
        schedIdx = [];
        for i = 1:numel(RSK.schedules)
            if strcmp(RSK.schedules(i).label, sourceSchedule)
                schedIdx = i;
                break
            end
        end
        if isempty(schedIdx)
            RSKerror(['sourceSchedule ''' sourceSchedule ''' not found in this RSK.']);
        end
    elseif numel(carrying) > 1
        labels = arrayfun(@(i) RSK.schedules(i).label, carrying, 'UniformOutput', false);
        RSKerror(['Channel ''' channel.longName ''' carries samples in more ' ...
                  'than one schedule (' strjoin(labels, ', ') '); supply ' ...
                  'sourceSchedule explicitly.']);
    elseif ~isempty(carrying)
        schedIdx = carrying(1);
    else
        RSKerror(['Channel ''' channel.longName ''' has no finite samples in ' ...
                  'any schedule of this RSK.']);
    end

    data = RSK.dataArrays{schedIdx};
    tsNativeMs = round(datenum2rsktime(cat(1, data(:).tstamp)));
    vals = cat(1, data(:).values);
    pNative = vals(:, ccol);

    % Apply the marine RSK's own EXCLUSION regions (native ms).
    [tsNativeMs, pNative] = applyexclusionmask(tsNativeMs, pNative, RSK);

    mask = isfinite(pNative);
    tsNativeMs = tsNativeMs(mask);
    pNative = pNative(mask);
    if isempty(tsNativeMs)
        RSKerror(['Channel ''' channel.longName ''' pressure data is empty ' ...
                  'after EXCLUSION-region filtering and non-finite removal.']);
    end

    % TRUE UTC ms: the source IS the marine RSK, so use the marine offset.
    tsUtcMs = tsNativeMs + marineOffsetMs;
    pDbar = pNative;
    serialId = num2str(RSK.instruments.serialID);
    name = channel.longName;
end


%% ========================================================================
function [tsMs, p] = applyexclusionmask(tsMs, p, ownerRSK)
    % Drop samples falling inside any EXCLUSION region of ownerRSK. Region
    % tstamps are stored in the owner's native timebase (RAW ms), so the mask
    % is applied in native ms BEFORE any UTC conversion.
    if ~isfield(ownerRSK, 'region') || isempty(ownerRSK.region)
        return
    end
    isExcl = strcmpi({ownerRSK.region.type}, 'EXCLUSION');
    if ~any(isExcl)
        return
    end
    excl = ownerRSK.region(isExcl);
    keep = true(size(tsMs));
    for r = 1:numel(excl)
        lo = excl(r).tstamp1;
        hi = excl(r).tstamp2;
        keep = keep & ~(tsMs >= lo & tsMs <= hi);
    end
    tsMs = tsMs(keep);
    p = p(keep);
end


%% ========================================================================
function RSK = appendatmpreschannel(RSK, channelId)
    % Append the pres002 / 'Atmospheric pressure' channel row. dbLongName is
    % set so RSK2RSKFULL writes the DB string 'Atmospheric pressure'.
    n = numel(RSK.channels);
    RSK.channels(n+1).channelID = channelId;
    RSK.channels(n+1).longName = 'Atmospheric pressure';
    RSK.channels(n+1).units = 'dbar';
    RSK.channels(n+1).shortName = 'pres002';
    RSK.channels(n+1).longNamePlainText = 'Atmospheric pressure';
    RSK.channels(n+1).unitsPlainText = 'dbar';
    % channelOrder mirrors the new instrumentChannel order (last + 1).
    if isfield(RSK.channels, 'channelOrder')
        existingOrders = [RSK.channels(1:n).channelOrder];
        RSK.channels(n+1).channelOrder = max(existingOrders) + 1;
    end
    if isfield(RSK.channels, 'availableGains')
        RSK.channels(n+1).availableGains = '';
    end
    if isfield(RSK.channels, 'isMeasured')
        RSK.channels(n+1).isMeasured = 1;
    end
    if isfield(RSK.channels, 'isDerived')
        RSK.channels(n+1).isDerived = 0;
    end
    if isfield(RSK.channels, 'dbLongName')
        RSK.channels(n+1).dbLongName = 'Atmospheric pressure';
    end
end


%% ========================================================================
function RSK = applyv2patmcolumn(RSK, correctedIdx, marineOffsetMs, bdataTsMs, bdataPressure)
    % v2 path: append the applied patm as a new 'Atmospheric pressure' data
    % column on the corrected (lone) schedule, aligned by true UTC ms.
    da = RSK.dataArrays{correctedIdx};
    pcol = size(cat(1, da(:).values), 2) + 1;  % new last column
    for e = 1:numel(da)
        nativeMs = round(datenum2rsktime(da(e).tstamp(:)));
        utcMs = nativeMs + marineOffsetMs;
        col = nan(numel(utcMs), 1);
        for j = 1:numel(utcMs)
            m = find(bdataTsMs == utcMs(j), 1);
            if ~isempty(m)
                col(j) = bdataPressure(m);
            end
        end
        da(e).values(:, pcol) = col;
    end
    RSK.dataArrays{correctedIdx} = da;
    % Pad the other schedules' data with a NaN column so all dataArrays keep a
    % consistent column count.
    RSK = appendnanchannel(RSK, correctedIdx, pcol);
    if correctedIdx == 1
        RSK.data = RSK.dataArrays{1};
    end
end


%% ========================================================================
function RSK = buildschpatmdataarray(RSK, correctedIdx, newScheduleId, ...
                                     marineOffsetMs, bdataTsMs, bdataPressure)
    % v3 path: append a sch_patm dataArray cloned from the corrected schedule
    % (partial denormalisation): pres002 column = applied patm, measured marine
    % columns = NaN, derived columns copied, scheduleId = newScheduleId.
    if isempty(correctedIdx)
        RSK.dataArrays{end+1} = [];
        return
    end

    atmCol = getchannelindex(RSK, 'Atmospheric pressure');

    % Step 1: ensure every existing dataArray has the atmospheric_pressure
    % column (NaN-filled) so the data table has a consistent column set.
    for i = 1:numel(RSK.dataArrays)
        da = RSK.dataArrays{i};
        if isempty(da)
            continue
        end
        for e = 1:numel(da)
            if size(da(e).values, 2) < atmCol
                da(e).values(:, atmCol) = nan(size(da(e).values, 1), 1);
            end
        end
        RSK.dataArrays{i} = da;
    end

    % Step 2: clone the corrected marine array.
    schPatm = RSK.dataArrays{correctedIdx};

    % Determine which channel columns are measured (non-atmospheric) -> NaN.
    measuredCols = [];
    for ci = 1:numel(RSK.channels)
        ch = RSK.channels(ci);
        ism = 0;
        if isfield(ch, 'isMeasured') && ~isempty(ch.isMeasured)
            ism = ch.isMeasured;
        end
        if ism == 1 && ~strcmpi(ch.longName, 'Atmospheric pressure')
            col = getchannelindex(RSK, ch.longName);
            measuredCols(end+1) = col; %#ok<AGROW>
        end
    end

    for e = 1:numel(schPatm)
        schPatm(e).scheduleId = newScheduleId * ones(size(schPatm(e).scheduleId));
        % Fill measured marine columns with NaN.
        for c = measuredCols
            if c <= size(schPatm(e).values, 2)
                schPatm(e).values(:, c) = NaN;
            end
        end
        % Fill the atmospheric_pressure column with applied patm (by UTC ms).
        nativeMs = round(datenum2rsktime(schPatm(e).tstamp(:)));
        utcMs = nativeMs + marineOffsetMs;
        col = nan(numel(utcMs), 1);
        for j = 1:numel(utcMs)
            m = find(bdataTsMs == utcMs(j), 1);
            if ~isempty(m)
                col(j) = bdataPressure(m);
            end
        end
        schPatm(e).values(:, atmCol) = col;
    end

    RSK.dataArrays{end+1} = schPatm;
end


%% ========================================================================
function tf = endswithci(s, suffix)
    % Case-insensitive endsWith.
    n = numel(suffix);
    tf = numel(s) >= n && strcmpi(s(end-n+1:end), suffix);
end


%% ========================================================================
function tf = startswithci(s, prefix)
    % Case-insensitive startsWith.
    n = numel(prefix);
    tf = numel(s) >= n && strcmpi(s(1:n), prefix);
end


%% ========================================================================
function parts = parseversion(ver)
    % Split a dotted version string into a numeric row vector, or [] if
    % malformed.
    parts = [];
    if isempty(ver)
        return
    end
    pieces = strsplit(ver, '.');
    out = zeros(1, numel(pieces));
    for i = 1:numel(pieces)
        v = str2double(pieces{i});
        if isnan(v) || ~isreal(v)
            parts = [];
            return
        end
        out(i) = v;
    end
    parts = out;
end


%% ========================================================================
function c = comparesemver(a, b)
    % Compare two dotted version strings: -1 (a<b), 0 (a==b), 1 (a>b).
    c = comparesemverparts(parseversion(a), parseversion(b));
end


%% ========================================================================
function c = comparesemverparts(a, b)
    % Compare two numeric version-part vectors with zero padding.
    n = max(numel(a), numel(b));
    a(end+1:n) = 0;
    b(end+1:n) = 0;
    c = 0;
    for i = 1:n
        if a(i) < b(i)
            c = -1;
            return
        elseif a(i) > b(i)
            c = 1;
            return
        end
    end
end
