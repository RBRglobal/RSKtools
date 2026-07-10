function RSK = RSKinairO2calibration(RSK, varargin)
% RSKinairO2calibration - Calibrate an ODO sensor from in-air data and add corrected ODO channels.
%
% Syntax:  RSK = RSKinairO2calibration(RSK, [OPTIONS])
%
% Locates in-air window(s), computes the salinity-uncompensated (S = 0) optode
% reading there, derives a calibration gain (constant, or a time-dependent linear
% drift fit when supported by >= 2 windows -- 2 windows define the line exactly,
% while a >= 3-window fit is significance/R^2-gated and otherwise falls back to
% the mean gain), applies it across the full record -- holding the gain constant
% at its endpoint values outside the span of the fitted windows rather than
% extrapolating the drift line --
% and adds the corrected ODO channel(s) ('Dissolved O2 saturation corrected'
% and/or 'Dissolved O2 concentration corrected'). The gain is written to the log.
%
% The numerical gain calculation lives in the standalone routines.inairO2calibration
% routine; this function is the RSK-aware wrapper.
%
% In-air reading (S = 0): when a saturation channel is present it is used (%
% saturation is salinity-independent, so it converts straight to the S = 0
% concentration via the Garcia-Gordon solubility). Otherwise the concentration
% channel is un-compensated for the firmware salinity/pressure correction
% (comp2uncomp), using the measured Salinity (NaN -> 0 in air) when a Salinity
% channel exists, or PSAL = 35 (the firmware's no-CTD assumption) when there is no
% conductivity/salinity channel. The absolute Pressure channel is optional: when
% absent, P = Patm is assumed (in air P ~ Patm), so the pressure factor is 1.
%
% Window selection: if 'window_start' is omitted, the first in-air window is
% auto-detected from salinity (a Salinity channel is REQUIRED for this). If
% 'window_start' is given, 5 samples are taken from each timestamp (no salinity
% needed). In both modes the selected samples are spaced at least 2 s apart:
% the subsampling drops the near-duplicate readings a logger sampling faster
% than 1 Hz produces, which would otherwise bias the gain. With a Salinity
% channel those points are validated to be in air (S = 0) and rejected
% otherwise.
%
% Inputs:
%    [Required] - RSK - Structure containing logger data.
%
%    [Optional] - humidity - Relative humidity (%). A scalar broadcasts to every
%                       window; a vector of length > 1 must equal the number of
%                       windows. Default [] -> 80 % is assumed (see Caution).
%
%                 patm - Atmospheric pressure (dbar). A scalar broadcasts; a
%                       vector of length > 1 must equal the number of windows.
%                       Default [] -> 10.1325 dbar (1 standard atmosphere).
%
%                 window_start - Start time(s) of the in-air window(s), as a
%                       MATLAB datenum or datetime in the same (UTC) time base as
%                       RSK timestamps. Each selects the 5 samples at least 2 s
%                       apart starting from it.
%                       Default [] -> a single in-air window is auto-detected from
%                       salinity (requires a Salinity channel).
%
%                 schedule - Schedule to work on (label string or 'default').
%                       'default' resolves to the schedule with the most non-NaN
%                       Conductivity samples, then Temperature, then schedule 1.
%
% Caution:
%    If 'patm' and/or 'humidity' are not provided, the defaults patm = 10.1325
%    dbar and humidity = 80 % are used. These are rough stand-ins and degrade the
%    calibration: accuracy is dominated by patm (a ~10 mbar / 0.1 dbar error
%    shifts corrected O2 by ~3 umol/L). Supply real barometer / reanalysis patm
%    and a measured/reanalysis humidity whenever possible.
%
% Outputs:
%    RSK - Structure with the corrected ODO channel(s) added.
%
% Example:
%    % CTD present -- auto-detect the in-air window from salinity:
%    rsk = RSKopen('deployment.rsk');
%    rsk = RSKreaddata(rsk);
%    rsk = RSKderiveseapressure(rsk);
%    rsk = RSKderivesalinity(rsk);            % required for auto-detection
%    rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325);
%
%    % ODO only, no CTD -- no Salinity channel, so pass the in-air window
%    % start time(s) explicitly (UTC datenum); O2 un-compensated at PSAL = 35:
%    rsk = RSKopen('odo.rsk');
%    rsk = RSKreaddata(rsk);
%    ws = datenum(2021, 10, 30, 0, 59, 8);    % UTC start of an in-air period
%    rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325, 'window_start', ws);
%
% See also: routines.inairO2calibration, RSKderiveO2.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com

% Optode-temperature channel shortNames (the foil thermistor, not the CTD).
OPTODE_TEMP_SHORTNAMES = {'temp01','temp15','temp16','temp17','temp24','temp25', ...
    'temp37','temp50','temp51','temp56','temp57','temp58','temp002','temp003','temp004'};
S_AIR = 1.0; S_WATER = 25.0; EQUILIBRATION_S = 60.0;
MIN_POINTS = 5; MAX_AUTO_POINTS = 10; R2_THRESHOLD = 0.9; NO_CTD_PSAL = 35.0;
MIN_SAMPLE_GAP_S = 2.0;  % min spacing between kept in-air points (RSKTOOLS-475 spec 4.2)
DEFAULT_PATM = 10.1325; DEFAULT_RH = 80.0;

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'humidity', [], @(x) isnumeric(x));
addParameter(p, 'patm', [], @(x) isnumeric(x));
addParameter(p, 'window_start', [], @(x) isnumeric(x) || isdatetime(x) || isempty(x));
addParameter(p, 'schedule', 'default', @(x) ischar(x) || isnumeric(x));
parse(p, RSK, varargin{:});

RSK = p.Results.RSK;
humidity = p.Results.humidity;
patm = p.Results.patm;
window_start = p.Results.window_start;
schedule = p.Results.schedule;

checkDataField(RSK)
scheduleId = resolveschedule(RSK, schedule);

% --- O2 channels: saturation (preferred for the gain) and/or concentration ---
satCol = o2channelindex(RSK, 'saturation');
concCol = o2channelindex(RSK, 'concentration');
if isempty(satCol) && isempty(concCol)
    RSKerror('RSKinairO2calibration requires a dissolved O2 saturation or concentration channel.');
end

% Without a saturation channel the gain is computed from the concentration
% channel, which is un-compensated and fed to the routine's Garcia-Gordon
% solubility (umol/L). A concentration channel in other units (mg/L, ml/L) would
% give a dimensionally wrong gain, so require umol/L on that path.
if isempty(satCol)
    concUnits = lower(strtrim(RSK.channels(concCol).units));
    concUnits = strrep(strrep(concUnits, char(181), 'u'), char(956), 'u');  % micro sign / greek mu -> u
    if ~strcmp(concUnits, 'umol/l')
        RSKerror(['In-air calibration from a concentration channel requires umol/L units ' ...
            '(got ''%s''); provide a saturation channel, or a concentration channel in umol/L.'], ...
            RSK.channels(concCol).units);
    end
end

% --- salinity (optional) ---
chanLong = lower({RSK.channels.longName});
hasSal = any(strcmp(chanLong, 'salinity'));
if hasSal
    salCol = getchannelindex(RSK, 'Salinity');
else
    salCol = [];
    warning('RSKtools:RSKinairO2calibration:noSalinity', ...
        ['No salinity/conductivity channel - window_start is required, the selected ' ...
         'points cannot be verified to be in air, and (on the concentration path) the ' ...
         'O2 is un-compensated assuming PSAL = %g.'], NO_CTD_PSAL);
end

% --- optode temperature (shortName-based selection) ---
optodeCol = [];
for i = 1:numel(RSK.channels)
    if ismember(RSK.channels(i).shortName, OPTODE_TEMP_SHORTNAMES)
        optodeCol = i;
        break
    end
end
if isempty(optodeCol)
    RSKerror(['No optode-temperature channel found (expected a shortName in ' ...
        strjoin(OPTODE_TEMP_SHORTNAMES, ', ') ').']);
end

% --- absolute pressure (Pressure, not sea pressure), optional ---
hasPres = any(strcmp(chanLong, 'pressure'));
if hasPres
    presCol = getchannelindex(RSK, 'Pressure');
else
    presCol = [];
end

% --- gather concatenated arrays across casts (detection + gain are global) ---
data = RSK.dataArrays{scheduleId};
castidx = getdataindex(RSK, 'scheduleId', scheduleId);
t0 = data(castidx(1)).tstamp(1);  % datenum, global start
% Elapsed seconds are derived from EXACT integer milliseconds (round of the datenum
% conversion), not datenum*86400 which loses ~us to floating-point cancellation. This
% matches pyRSKtools' datetime64[ms] time base so the >= MIN_SAMPLE_GAP_S window
% subsample selects identical points (hence an identical gain) in both toolboxes.
ms0 = round((t0 - 719529) * 86400000);

timeS = []; odoAll = []; salAll = []; satAll = []; concAll = []; presAll = [];
for ndx = castidx
    timeS  = [timeS;  (round((data(ndx).tstamp - 719529) * 86400000) - ms0) / 1000];  %#ok<AGROW> elapsed seconds
    odoAll = [odoAll; data(ndx).values(:, optodeCol)];   %#ok<AGROW>
    if hasSal,          salAll  = [salAll;  data(ndx).values(:, salCol)];  end %#ok<AGROW>
    if ~isempty(satCol),  satAll  = [satAll;  data(ndx).values(:, satCol)];  end %#ok<AGROW>
    if ~isempty(concCol), concAll = [concAll; data(ndx).values(:, concCol)]; end %#ok<AGROW>
    if hasPres,         presAll = [presAll; data(ndx).values(:, presCol)]; end %#ok<AGROW>
end

if isfinite(optodeCol) && ~any(isfinite(odoAll))
    RSKerror('Optode-temperature channel is entirely NaN.');
end

% --- window detection ---
if isempty(window_start)
    if ~hasSal
        RSKerror(['RSKinairO2calibration auto-detection requires a Salinity channel; ' ...
            'pass window_start to calibrate without one.']);
    end
    [airMask, waterMask] = salinityMasks(salAll, S_AIR, S_WATER);
    windows = findWindowsAuto(airMask, waterMask, timeS, EQUILIBRATION_S, MIN_POINTS, MAX_AUTO_POINTS, MIN_SAMPLE_GAP_S);
else
    if isdatetime(window_start), window_start = datenum(window_start); end
    wsSeconds = (round((window_start(:) - 719529) * 86400000) - ms0) / 1000;
    if hasSal
        airMask = salinityMasks(salAll, S_AIR, S_WATER);
    else
        airMask = [];
    end
    windows = findWindowsUser(timeS, wsSeconds, airMask, MIN_POINTS, MIN_SAMPLE_GAP_S);
end
nWindows = numel(windows);
patmList = broadcastParam(patm, DEFAULT_PATM, nWindows, 'patm');
rhList = broadcastParam(humidity, DEFAULT_RH, nWindows, 'humidity');

% --- per-window gain via the routine ---
% The routine emits an unconditional S=0 warning; suppress it here because the
% wrapper has already produced the salinity-uncompensated concentration.
wstate = warning('off', 'RSKtools:inairO2calibration:salinityUncompensated');
cleanupWarn = onCleanup(@() warning(wstate));

perWindowGain = zeros(nWindows, 1);
perWindowTime = zeros(nWindows, 1);
for k = 1:nWindows
    idx = windows{k};
    if hasPres, pWin = presAll(idx); else, pWin = patmList(k); end
    if ~isempty(satCol),  satWin  = satAll(idx);  else, satWin  = []; end
    if ~isempty(concCol), concWin = concAll(idx); else, concWin = []; end
    if hasSal,            salWin  = salAll(idx);  else, salWin  = []; end
    concUncomp = inairUncompConc(satWin, concWin, odoAll(idx), pWin, salWin, patmList(k), NO_CTD_PSAL);
    g = routines.inairO2calibration(concUncomp, odoAll(idx), patmList(k), rhList(k));
    perWindowGain(k) = g;
    perWindowTime(k) = mean(timeS(idx), 'omitnan');
end

% A window with no usable (finite, non-zero) O2 yields a non-finite gain; fail
% loudly rather than silently writing all-NaN/all-Inf corrected channels.
if any(~isfinite(perWindowGain))
    badT = perWindowTime(~isfinite(perWindowGain));
    RSKerror(sprintf(['In-air calibration produced a non-finite gain for window(s) near ' ...
        't = %s s; those windows have no usable (finite, non-zero) O2 data.'], ...
        mat2str(round(badT(:)', 1))));
end

model = fitGain(perWindowGain, perWindowTime, R2_THRESHOLD);

% --- apply the gain to the full series and add the corrected channel(s) ---
added = {};
if ~isempty(satCol)
    sn = RSK.channels(satCol).shortName;
    un = RSK.channels(satCol).units;
    RSK = addchannelmetadata(RSK, 'shortName', sn, 'longName', 'Dissolved O2 saturation corrected', ...
        'units', un, 'unitsPlainText', un);
    col = getchannelindex(RSK, 'Dissolved O2 saturation corrected');
    for ndx = castidx
        tcast = (round((data(ndx).tstamp - 719529) * 86400000) - ms0) / 1000;
        RSK.dataArrays{scheduleId}(ndx).values(:, col) = ...
            applyGain(model, data(ndx).values(:, satCol), tcast);
    end
    RSK = appendnanchannel(RSK, scheduleId, col);
    added{end+1} = 'Dissolved O2 saturation corrected';
end

% Concentration output: use a native concentration channel, or derive one from
% saturation when a Salinity channel is present (RSKderiveO2 needs salinity).
if isempty(concCol) && ~isempty(satCol) && hasSal
    RSK = RSKderiveO2(RSK, 'toDerive', 'concentration', 'unit', 'umol/l');
    concCol = o2channelindex(RSK, 'concentration');
    data = RSK.dataArrays{scheduleId};  % refresh: RSKderiveO2 added a column
end
if ~isempty(concCol)
    sn = RSK.channels(concCol).shortName;
    un = RSK.channels(concCol).units;
    RSK = addchannelmetadata(RSK, 'shortName', sn, 'longName', 'Dissolved O2 concentration corrected', ...
        'units', un, 'unitsPlainText', un);
    col = getchannelindex(RSK, 'Dissolved O2 concentration corrected');
    for ndx = castidx
        tcast = (round((data(ndx).tstamp - 719529) * 86400000) - ms0) / 1000;
        RSK.dataArrays{scheduleId}(ndx).values(:, col) = ...
            applyGain(model, data(ndx).values(:, concCol), tcast);
    end
    RSK = appendnanchannel(RSK, scheduleId, col);
    added{end+1} = 'Dissolved O2 concentration corrected';
end

if strcmp(model.kind, 'constant')
    gainMsg = sprintf('gain=%.5f (constant)', model.value);
else
    gainMsg = sprintf('gain(t)=%.3e*t+%.5f (linear drift)', model.slope, model.intercept);
end
logentry = sprintf('%s: in-air ODO calibration over %d window(s) via inairO2calibration%s; %s.', ...
    strjoin(added, ' / '), nWindows, scheduletag(RSK, scheduleId), gainMsg);
RSK = RSKappendtolog(RSK, logentry);

% Sync RSK.data snapshot at public-function exit.
RSK.data = RSK.dataArrays{1};

end


% =========================================================================== %
% Local helpers (wrapper-internal; mirror pyrsktools._rsk._utils)
% =========================================================================== %
function [air, water] = salinityMasks(S, sAir, sWater)
% In air the conductivity is ~0 so TEOS-10 salinity is NaN; NaN counts as in-air.
air = isnan(S) | (S < sAir);
water = S > sWater;
end


function runs = contiguousRuns(air)
idx = find(air(:));
runs = {};
if isempty(idx), return; end
breaks = find(diff(idx) > 1);
starts = [idx(1); idx(breaks + 1)];
ends   = [idx(breaks); idx(end)];
for i = 1:numel(starts)
    runs{end+1} = (starts(i):ends(i))'; %#ok<AGROW>
end
end


function out = decimateMinGap(idx, timeS, minGap)
% Subsample time-sorted idx so consecutive kept samples are >= minGap apart (greedy
% from the earliest). Drops the near-duplicate readings a fast logger produces
% (RSKTOOLS-475 spec 4.2).
idx = idx(:);
if isempty(idx)
    out = idx;
    return
end
t = timeS(idx);
keepMask = false(numel(idx), 1);
keepMask(1) = true;
last = t(1);
for j = 2:numel(idx)
    if t(j) - last >= minGap
        keepMask(j) = true;
        last = t(j);
    end
end
out = idx(keepMask);
end


function sel = selectAuto(run, timeS, eqS, maxP, minGap)
% Drop the first eqS of the run, subsample to >= minGap spacing, then keep the last maxP.
t = timeS(run);
equilibrated = run((t - t(1)) >= eqS);
spaced = decimateMinGap(equilibrated, timeS, minGap);
if numel(spaced) > maxP
    sel = spaced(end - maxP + 1:end);
else
    sel = spaced;
end
end


function windows = findWindowsAuto(air, water, timeS, eqS, minP, maxP, minGap)
windows = {};
waterIdx = find(water);
if ~isempty(waterIdx)
    entry = waterIdx(1);
    if entry - 1 >= 1 && air(entry - 1)
        runEnd = entry - 1;
        runStart = runEnd;
        while runStart - 1 >= 1 && air(runStart - 1)
            runStart = runStart - 1;
        end
        run = (runStart:runEnd)';
        sel = selectAuto(run, timeS, eqS, maxP, minGap);
        if numel(sel) >= minP
            windows = {sel};
            return
        end
        RSKerror(sprintf(['In-air window before first water entry has only %d points ' ...
            'after the %g s equilibration drop; need >= %d.'], numel(sel), eqS, minP));
    end
end
% Fallback: first contiguous air run anywhere with enough points.
runs = contiguousRuns(air);
for i = 1:numel(runs)
    sel = selectAuto(runs{i}, timeS, eqS, maxP, minGap);
    if numel(sel) >= minP
        windows = {sel};
        return
    end
end
RSKerror(sprintf(['No in-air window with >= %d points after the equilibration drop ' ...
    'was found; pass window_start explicitly.'], minP));
end


function windows = findWindowsUser(timeS, wsSeconds, air, minP, minGap)
% Take minP samples (subsampled to >= minGap spacing) from each window-start time.
% With an air mask, the selected points are validated to be in air (S = 0).
windows = {};
n = numel(timeS);
for w = wsSeconds(:)'
    start = find(timeS >= w, 1);
    if isempty(start)
        RSKerror(sprintf('No samples at or after window_start %g s.', w));
    end
    spaced = decimateMinGap((start:n)', timeS, minGap);
    if numel(spaced) < minP
        RSKerror(sprintf(['Fewer than %d samples >= %g s apart after window_start %g s; ' ...
            'cannot form an in-air window.'], minP, minGap, w));
    end
    run = spaced(1:minP);
    if ~isempty(air) && ~all(air(run))
        RSKerror(sprintf(['Salinity is not zero for all %d points after window_start ' ...
            '%g s; not acceptable for an in-air calibration.'], minP, w));
    end
    windows{end+1} = run; %#ok<AGROW>
end
end


function out = comp2uncomp(salinity, optodeTemp, absPressure, o2comp, patm)
% Remove the RBR firmware salinity + pressure compensation (port of O2_comp2uncomp.m).
S = salinity(:);
topt = optodeTemp(:);
P = absPressure(:);
o2 = o2comp(:);
Fcp = 1.0 + 3.2e-5 * (P - patm);
Ts = log((298.15 - topt) ./ (273.15 + topt));
Fcs = exp(S .* (-6.24097e-3 - 6.93498e-3 * Ts - 6.90358e-3 * Ts.^2 - 4.29155e-3 * Ts.^3) ...
    - 3.1168e-7 * S.^2);
out = o2 ./ Fcp ./ Fcs;
end


function out = inairUncompConc(saturation, concentration, optodeTemp, absPressure, salinity, patm, noCtdPsal)
% Salinity-uncompensated (S = 0) concentration for a set of in-air points.
if ~isempty(saturation)
    out = saturation(:) / 100.0 .* saturationSolubility(optodeTemp(:), 0.0);
elseif ~isempty(concentration)
    if ~isempty(salinity)
        S = salinity(:);
        S(isnan(S)) = 0.0;
    else
        S = noCtdPsal;
    end
    out = comp2uncomp(S, optodeTemp, absPressure, concentration, patm);
else
    RSKerror('In-air calibration requires an O2 saturation or concentration channel.');
end
end


function sol = saturationSolubility(temp, sal)
% Garcia & Gordon (1992) O2 solubility (umol/L); local copy of the routine's.
scaT = log((298.15 - temp) ./ (273.15 + temp));
tcorr = 44.6596 * exp( ...
    2.00907 + 3.22014 * scaT + 4.05010 * scaT.^2 + 4.94457 * scaT.^3 ...
    - 2.56847e-1 * scaT.^4 + 3.88767 * scaT.^5);
scorr = exp( ...
    sal .* (-6.24523e-3 - 7.37614e-3 * scaT - 1.03410e-2 * scaT.^2 - 8.17083e-3 * scaT.^3) ...
    - 4.88682e-7 * sal.^2);
sol = tcorr .* scorr;
end


function model = fitGain(g, t, r2Threshold)
% Decide between a constant gain and a linear gain(t).
g = g(:);
t = t(:);
if numel(g) == 1
    model = struct('kind', 'constant', 'value', g(1));
    return
end
% Time span of the fitted windows. applyGain holds the gain constant at its
% endpoint values outside [tLo, tHi] rather than extrapolating the drift line
% across the whole record (RSKTOOLS-482).
tLo = min(t);
tHi = max(t);
if numel(g) == 2
    % Two windows define a line exactly (R^2 == 1; the slope standard error is
    % undefined with zero residual degrees of freedom), so accept the drift line
    % directly rather than averaging (RSKTOOLS-482). Equal timestamps -> no
    % slope -> use the mean.
    if t(2) ~= t(1)
        slope = (g(2) - g(1)) / (t(2) - t(1));
        intercept = g(1) - slope * t(1);
        model = struct('kind', 'linear', 'slope', slope, 'intercept', intercept, ...
            'tLo', tLo, 'tHi', tHi);
    else
        model = struct('kind', 'constant', 'value', mean(g));
    end
    return
end
if numel(g) >= 3
    X = [t, ones(numel(t), 1)];
    beta = X \ g;
    slope = beta(1);
    intercept = beta(2);
    pred = X * beta;
    ssres = sum((g - pred).^2);
    sstot = sum((g - mean(g)).^2);
    if sstot > 0, r2 = 1 - ssres / sstot; else, r2 = 0; end
    dof = numel(g) - 2;
    significant = false;
    if dof > 0
        sigma2 = ssres / dof;
        covb = sigma2 * inv(X' * X); %#ok<MINV>
        se = sqrt(diag(covb));
        significant = isfinite(se(1)) && isfinite(se(2)) ...
            && abs(slope) >= se(1) && abs(intercept) >= se(2);
    end
    if significant && r2 >= r2Threshold
        model = struct('kind', 'linear', 'slope', slope, 'intercept', intercept, ...
            'tLo', tLo, 'tHi', tHi);
        return
    end
end
model = struct('kind', 'constant', 'value', mean(g));
end


function out = applyGain(model, value, timeS)
value = value(:);
if strcmp(model.kind, 'constant')
    out = model.value * value;
else
    % Hold the gain constant at its endpoint values outside the fitted window
    % span so the drift line is never extrapolated across the record.
    tClamped = min(max(timeS(:), model.tLo), model.tHi);
    out = (model.slope * tClamped + model.intercept) .* value;
end
end


function out = broadcastParam(value, default, nWindows, name)
if isempty(value)
    out = repmat(default, nWindows, 1);
    return
end
v = value(:);
if isscalar(v)
    out = repmat(v, nWindows, 1);
    return
end
if numel(v) ~= nWindows
    RSKerror(sprintf(['%s has %d values but %d in-air window(s) were used; ' ...
        'pass a scalar (broadcast) or exactly %d values.'], name, numel(v), nWindows, nWindows));
end
out = v;
end
