function [temperatureCorrected, mask, version] = correcttempADCcal(temperature, time)
% correcttempADCcal - Remove periodic A2D self-calibration outliers from temperature.
%
% Version: 1.0.0
%
% Syntax:  [temperatureCorrected, mask]          = routines.correcttempADCcal(temperature, time)
%          [temperatureCorrected, mask, version] = routines.correcttempADCcal(temperature, time)
%
% Standalone, array-in / array-out routine (no RSK object, no file I/O). RBR
% instruments' analogue-to-digital (A2D) converter recalibrates periodically;
% while it does, one or more temperature samples are affected and become
% outliers. This routine detects those recurring outliers and replaces the
% affected samples by interpolation from clean neighbours.
%
% The self-cal event is driven by the instrument's own 60-s clock cycle, and the
% same clock stamps every sample, so once the cycle's phase is locked the
% contaminated samples in the whole record are determined exactly (the ADC does
% not skip cycles, and the timestamps do not drift relative to the cycle). If the
% phase cannot be locked the routine makes no change and returns the series
% unchanged rather than fabricating a correction.
%
% This routine depends only on base MATLAB so it can be lifted into another
% repository unchanged.
%
% Inputs:
%    [Required] - temperature - Temperature samples (degrees C), N-by-1.
%
%                 time - Matching sample times in SECONDS, N-by-1. Elapsed or
%                        absolute both work: the routine phase-locks on the 60-s
%                        self-cal cycle, so it only needs the 60-s periodicity and
%                        a consistent phase, not an absolute reference. The
%                        intervals must be the true sample spacing.
%
% Outputs:
%    temperatureCorrected - Cleaned series (defect removed, still a valid
%                           temperature; a drop-in replacement for temperature).
%
%    mask - Logical N-by-1, true for the samples that were actually corrected. A
%           detected run that was skipped (no finite neighbour, or the whole
%           series) or whose interpolated proposal clamped to no change is
%           excluded, so sum(mask) is the number of samples genuinely modified.
%
%    version - This routine's own semantic version, for logging.
%
% If the periodic A2D self-calibration signature cannot be confirmed (the
% instrument does not perform it, or the record is too short to verify), the
% routine returns the series unchanged with an all-false mask -- it never
% fabricates a correction and raises no error.
%
% Example:
%    [tCorr, mask] = routines.correcttempADCcal(temperature, tstamp);
%
% See also: RSKcorrecttempADCcal.

% correcttempADCcal.m — v1.0.0
% SPDX-FileCopyrightText: 2026 RBR Ltd.
% SPDX-License-Identifier: Apache-2.0

version = '1.0.0';

temperature = double(temperature(:));
time = double(time(:));

if numel(temperature) ~= numel(time)
    error('RSKtools:correcttempADCcal:badInput', ...
        'temperature and time must be the same length (%d vs %d).', ...
        numel(temperature), numel(time));
end
if numel(time) >= 2 && any(diff(time) < 0)
    error('RSKtools:correcttempADCcal:badInput', ...
        'time must be non-decreasing (sort the inputs first).');
end

% Integer microseconds from seconds: the routine phase-locks on the 60-s self-cal
% cycle, so only the 60-s periodicity matters (elapsed or absolute seconds both
% work); rounding to microseconds keeps the phase grid exact and tie-stable.
tUs = round(time * 1e6);

runs = detectSpikeRuns(tUs, temperature);
temperatureCorrected = applyReplacement(temperature, runs);

% Mask the samples whose value was actually changed. applyReplacement skips a
% run with no finite neighbour (and a whole-series run) and clamps upward /
% over-large proposals to no change, so a sample in a detected run is not
% necessarily corrected. Deriving the mask from the realised change (finite and
% value differs) keeps sum(mask) equal to the number of samples truly modified
% and matches the Python routine's mask semantics.
mask = isfinite(temperature) & (temperatureCorrected ~= temperature);

end


% --- detection --------------------------------------------------------------
function runs = detectSpikeRuns(t, y)
K_SIGMA           = 5.0;
BASELINE_WIN      = 5;
MAX_RUN_SECONDS   = 2.0;
PHASE_TOL_SECONDS = 2.0;
THRESHOLD_MIN_C   = 1.5e-4;
THRESHOLD_MAX_C   = 5.0e-4;

n = numel(y);
if n < 3
    runs = zeros(0, 2);  % too short to lock a phase -> no correction
    return;
end

% Median-of-diffs, not mean: mid-record gaps would inflate a mean-based estimate
% and wreck every rate-aware threshold downstream. t is integer microseconds.
diffsS = diff(t) / 1e6;
dtS = median(diffsS);
if dtS <= 0
    runs = zeros(0, 2);  % cannot determine sample rate -> no correction
    return;
end
noiseWin        = max(9, round(60.0 / dtS));   % ~1 minute
maxRunSamples   = max(1, round(MAX_RUN_SECONDS / dtS));
phaseTolSamples = max(1, round(PHASE_TOL_SECONDS / dtS));

baseline = rollingMedian(y, BASELINE_WIN);
residual = y - baseline;

% Local robust sigma (rolling MAD of |residual|), clipped so a collapsed sigma
% can't drop the threshold to 0 nor an inflated one push it past a real spike.
rollingMad = rollingMedian(abs(residual), noiseWin);
localSigma = 1.4826 * rollingMad;
finiteSigma = localSigma(isfinite(localSigma));
if ~isempty(finiteSigma)
    localSigma(~isfinite(localSigma)) = median(finiteSigma);
end
threshold = min(max(K_SIGMA * localSigma, THRESHOLD_MIN_C), THRESHOLD_MAX_C);

amplitudeFlag = residual > threshold;

phaseS = learnPhase(t, amplitudeFlag);
if isempty(phaseS)
    runs = zeros(0, 2);  % no 60-s self-cal pattern detected -> no correction
    return;
end

% Modal run length from amplitude-flagged runs whose start sits within phase tol.
ampRuns = groupRuns(amplitudeFlag);
modalLen = 1;
if ~isempty(ampRuns)
    lengths = ampRuns(:, 2) - ampRuns(:, 1) + 1;
    starts  = ampRuns(:, 1);
    tolS = phaseTolSamples * dtS;
    startOffsets = minuteOffsetSeconds(t(starts));
    keep = (mod60Distance(startOffsets, phaseS) <= tolS) & (lengths <= maxRunSamples);
    if any(keep)
        modalLen = mode(lengths(keep));
    end
end

runs = gridRuns(t, phaseS, modalLen);
end


function cleaned = applyReplacement(y, runs)
% Linear-interpolate across each flagged run, using only FINITE neighbours so a
% NaN/Inf beside a spike is never propagated into the correction. The proposed
% replacement is clipped per-sample to [-MAX_CORRECTION_C, 0] so the always-
% positive self-cal shape is preserved and no sample moves more than a plausible
% spike amplitude.
MAX_CORRECTION_C = 2.0e-3;
cleaned = y;
n = numel(y);
for k = 1:size(runs, 1)
    s = runs(k, 1);
    e = runs(k, 2);
    width = e - s + 1;
    leftOk  = s > 1 && isfinite(y(s - 1));
    rightOk = e < n && isfinite(y(e + 1));
    rawSlice = y(s:e);
    if leftOk && rightOk
        y0 = y(s - 1);
        y1 = y(e + 1);
        alpha = (1:width)' / (width + 1);
        proposed = (1 - alpha) * y0 + alpha * y1;
    elseif rightOk
        proposed = repmat(y(e + 1), width, 1);
    elseif leftOk
        proposed = repmat(y(s - 1), width, 1);
    else
        continue;  % no finite neighbour to interpolate from: leave unchanged
    end
    delta = min(max(proposed - rawSlice, -MAX_CORRECTION_C), 0.0);
    cleaned(s:e) = rawSlice + delta;
end
end


% --- helpers ----------------------------------------------------------------
function out = rollingMedian(x, window)
% Centred rolling median, odd window, shrinking window at the edges (matches the
% Python routine's pandas-style min_periods=1 behaviour closely enough).
if mod(window, 2) == 0
    window = window + 1;
end
out = movmedian(x, window, 'omitnan', 'Endpoints', 'shrink');
end


function runs = groupRuns(flagged)
idx = find(flagged(:));
if isempty(idx)
    runs = zeros(0, 2);
    return;
end
breaks = find(diff(idx) > 1);
starts = [idx(1); idx(breaks + 1)];
ends   = [idx(breaks); idx(end)];
runs = [starts, ends];
end


function d = mod60Distance(a, b)
d = abs(a - b);
d = min(d, 60.0 - d);
end


function off = minuteOffsetSeconds(tUs)
% Offset-into-minute in seconds (0..60) for each integer-microsecond timestamp.
off = mod(tUs, 60e6) / 1e6;
end


function phaseS = learnPhase(t, amplitudeFlag)
MIN_EVENTS_FOR_PHASE       = 5;
PHASE_PEAK_SIGNIFICANCE    = 3.0;
PHASE_PEAK_VS_BEST_OUTSIDE = 1.8;
PHASE_TOL_SECONDS          = 2.0;

phaseS = [];
runs = groupRuns(amplitudeFlag);
if size(runs, 1) < MIN_EVENTS_FOR_PHASE
    return;
end

firstIdx = runs(:, 1);
offsets = minuteOffsetSeconds(t(firstIdx));

edges = 0:60;
counts = histcounts(offsets, edges);   % 60 bins: [0,1), ..., [59,60)
[peakCount, peakBin] = max(counts);    % peakBin in 1..60

otherBins = counts;
otherBins(peakBin) = [];
noiseFloor = max(median(otherBins), 1.0);
if peakCount < PHASE_PEAK_SIGNIFICANCE * noiseFloor
    return;
end

tolBins = max(1, round(PHASE_TOL_SECONDS));
binIdx = 0:59;
peakIdx = peakBin - 1;
distances = min(abs(binIdx - peakIdx), 60 - abs(binIdx - peakIdx));
outside = distances > tolBins;
if any(outside)
    bestOutside = max(max(counts(outside)), 1.0);
    if peakCount < PHASE_PEAK_VS_BEST_OUTSIDE * bestOutside
        return;
    end
end

inPeak = (offsets >= edges(peakBin)) & (offsets < edges(peakBin + 1));
phaseS = median(offsets(inPeak));
end


function runs = gridRuns(t, phaseS, runLength)
% Emit one run per 60-s grid slot across the full record: for each minute
% boundary, land on the sample nearest (minute + phase), then flag runLength
% contiguous samples. Amplitude is not consulted here.
n = numel(t);
if n == 0
    runs = zeros(0, 2);
    return;
end

% t is integer microseconds; mirror the Python routine's integer-us grid.
firstMinuteUs = floor(t(1) / 60e6) * 60e6;
firstGridUs = firstMinuteUs + round(phaseS * 1e6);
if firstGridUs < t(1)
    firstGridUs = firstGridUs + 60e6;   % otherwise sample 1 would be wrongly flagged
end
gridTimes = (firstGridUs:60e6:t(end))';
if isempty(gridTimes)
    runs = zeros(0, 2);
    return;
end

% Nearest sample index per grid time (t is non-decreasing). Two-pointer sweep
% handles duplicate timestamps and data gaps without requiring strict monotonicity.
chosen = zeros(numel(gridTimes), 1);
j = 1;
for i = 1:numel(gridTimes)
    g = gridTimes(i);
    while j < n && t(j) < g
        j = j + 1;
    end
    if j > 1 && abs(t(j - 1) - g) <= abs(t(j) - g)
        chosen(i) = j - 1;
    else
        chosen(i) = j;
    end
end

% Data gaps can map multiple grid times to the same sample; unique collapses them.
starts = unique(chosen);
ends = min(starts + runLength - 1, n);
runs = [starts(:), ends(:)];
end
