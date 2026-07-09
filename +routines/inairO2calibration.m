function [gain, dissolvedO2ConcentrationCorrected, dissolvedO2SaturationCorrected, ...
          gainSeries, pO2air, version] = inairO2calibration( ...
          dissolvedO2Concentration, odoTemperature, patm, humidity)
% inairO2calibration - In-air calibration gain for an optical dissolved-oxygen (ODO) sensor.
%
% Version: 1.0.0
%
% Syntax:  [gain, concCorrected, satCorrected, gainSeries, pO2air, version] = routines.inairO2calibration(dissolvedO2Concentration, odoTemperature, patm, humidity)
%
% Computes the multiplicative gain that brings an optode's in-air readings onto
% the atmospheric reference, following the SCOR WG 142 / Bittig in-air procedure.
% For each in-air sample the reference partial pressure pO2air is computed from
% atmospheric physics and compared with the optode's partial pressure pO2; the
% per-sample ratio is m = pO2air / pO2 and the returned gain is its nan-mean.
%
% This is a pure, standalone routine (no RSK object, no file I/O); the RSK-aware
% wrapper RSKinairO2calibration prepares the inputs (in-air window selection and
% salinity un-compensation) and writes the results back to the file. It depends
% only on base MATLAB so it can be lifted into another repository unchanged. The
% oxygen conversions are the SCOR WG 142 (Bittig) helpers, with the Garcia &
% Gordon (1992) solubility re-fit and the Weiss & Price (1980) water-vapour
% pressure.
%
% Caution:
%    dissolvedO2Concentration MUST be salinity-uncompensated (S = 0). RBR ODO
%    firmware salinity-compensates its output; that compensation must be stripped
%    first, or the gain is biased. The routine cannot detect compensated input, so
%    it issues a warning on every call.
%
% Inputs:
%    [Required] - dissolvedO2Concentration - Dissolved O2 concentration (umol/L),
%                       salinity-uncompensated (S = 0), N-by-1.
%
%                 odoTemperature - The optode's own temperature (degrees C),
%                       N-by-1 (same length as dissolvedO2Concentration).
%
%                 patm - Atmospheric (sea-surface) pressure (dbar); scalar or
%                       N-by-1.
%
%                 humidity - Relative humidity (%); scalar or N-by-1.
%
% Outputs:
%    gain - Scalar calibration, nanmean(pO2air ./ pO2_optode).
%
%    dissolvedO2ConcentrationCorrected - gain .* concentration (umol/L), N-by-1.
%
%    dissolvedO2SaturationCorrected - gain .* saturation (%), where saturation
%                 is converted from the input concentration via O2ctoO2s, N-by-1.
%
%    gainSeries - Per-sample gain m = pO2air ./ pO2 (a stability check), N-by-1.
%                 Non-finite ratios (e.g. from a sample reading 0) are set to NaN
%                 and excluded from gain.
%
%    pO2air - Reference atmospheric pO2 (mbar), N-by-1.
%
%    version - (Optional) This routine's own semantic version, for logging.
%
% References:
%    Bittig, H. C., et al. (2018), SCOR WG 142 in-air calibration procedure.
%
%    Garcia, H. E., & Gordon, L. I. (1992), Limnol. Oceanogr. 37(6), 1307-1312.
%
%    Weiss, R. F., & Price, B. A. (1980), Mar. Chem. 8, 347-359.
%
% Example:
%    [gain, concCorr, satCorr] = routines.inairO2calibration(o2, odotemp, 10.1325, 80);
%
% See also: RSKinairO2calibration.

% inairO2calibration.m — v1.0.0
% SPDX-FileCopyrightText: 2026 RBR Ltd.
% SPDX-License-Identifier: Apache-2.0

version = '1.0.0';

warning('RSKtools:inairO2calibration:salinityUncompensated', ...
    ['inairO2calibration expects salinity-UNCOMPENSATED O2 concentration at S = 0; ' ...
     'strip any firmware/Ruskin salinity compensation before calling, or the gain ' ...
     'will be biased.']);

o2 = double(dissolvedO2Concentration(:));
temp = double(odoTemperature(:));
patm = double(patm(:));
rh = double(humidity(:));

n = numel(o2);
if numel(temp) ~= n
    error('RSKtools:inairO2calibration:badInput', ...
        'dissolvedO2Concentration and odoTemperature must be the same length (%d vs %d).', ...
        n, numel(temp));
end
if isscalar(patm)
    patm = repmat(patm, n, 1);
end
if isscalar(rh)
    rh = repmat(rh, n, 1);
end
if numel(patm) ~= n || numel(rh) ~= n
    error('RSKtools:inairO2calibration:badInput', ...
        'patm and humidity must be scalar or match the concentration length.');
end

sal = 0.0;  % foil in air
ph2o = waterVaporPressure(temp, sal);
pO2air = XO2() .* (patm * 100.0 - (rh / 100.0) .* ph2o);  % dbar->mbar via *100

pO2 = O2ctoO2p(o2, temp, sal, 0.0);
o2sat = O2ctoO2s(o2, temp, sal, 0.0);

gainSeries = pO2air ./ pO2;
% Treat non-finite per-sample gains as unusable so they are ignored by the mean,
% just like NaN gaps: e.g. a dropout reading exactly 0 makes pO2 = 0 and the ratio
% +/-Inf, which would otherwise poison the mean (Inf is not omitted like NaN).
gainSeries(~isfinite(gainSeries)) = NaN;
if any(isfinite(gainSeries))
    gain = mean(gainSeries, 'omitnan');
else
    gain = NaN;
end

dissolvedO2ConcentrationCorrected = gain .* o2;
dissolvedO2SaturationCorrected = gain .* o2sat;

end


% --- physical constants (identical to the SCOR WG 142 MATLAB package) --------
function v = XO2()
v = 0.20946;        % mole fraction of O2 in dry air (Glueckauf 1951)
end
function v = P_ATM_STD()
v = 1013.25;        % standard sea-level atmospheric pressure (mbar)
end
function v = VM()
v = 0.317;          % molar volume term (Enns et al. 1965)
end
function v = R_GAS()
v = 8.314;          % universal gas constant, J mol^-1 K^-1
end


% --- bundled SCOR WG 142 (Bittig) conversions --------------------------------
function sol = saturationSolubility(temp, sal)
% Garcia & Gordon (1992) O2 solubility (umol/L) at 1 atm total pressure.
scaT = log((298.15 - temp) ./ (273.15 + temp));
tcorr = 44.6596 * exp( ...
    2.00907 ...
    + 3.22014 * scaT ...
    + 4.05010 * scaT.^2 ...
    + 4.94457 * scaT.^3 ...
    - 2.56847e-1 * scaT.^4 ...
    + 3.88767 * scaT.^5);
scorr = exp( ...
    sal .* ( ...
        -6.24523e-3 ...
        - 7.37614e-3 * scaT ...
        - 1.03410e-2 * scaT.^2 ...
        - 8.17083e-3 * scaT.^3) ...
    - 4.88682e-7 * sal.^2);
sol = tcorr .* scorr;
end


function ph2o = waterVaporPressure(temp, sal)
% Saturated water-vapour partial pressure pH2O (mbar), Weiss & Price (1980).
tAbs = temp + 273.15;
ph2o = P_ATM_STD() * exp( ...
    24.4543 ...
    - 67.4509 * (100.0 ./ tAbs) ...
    - 4.8489 * log(tAbs / 100.0) ...
    - 5.44e-4 * sal);
end


function pO2 = O2ctoO2p(o2Conc, temp, sal, presDbar)
% Molar O2 concentration (umol/L) -> O2 partial pressure pO2 (mbar).
sol = saturationSolubility(temp, sal);
ph2o = waterVaporPressure(temp, sal);
pressureTerm = exp(VM() .* presDbar ./ (R_GAS() .* (temp + 273.15)));
pO2 = o2Conc .* (XO2() .* (P_ATM_STD() - ph2o)) ./ sol .* pressureTerm;
end


function sat = O2ctoO2s(o2Conc, temp, sal, presDbar, pAtm)
% Molar O2 concentration (umol/L) -> O2 saturation (%).
if nargin < 5
    pAtm = P_ATM_STD();
end
sol = saturationSolubility(temp, sal);
ph2o = waterVaporPressure(temp, sal);
pressureTerm = exp(VM() .* presDbar ./ (R_GAS() .* (temp + 273.15)));
sat = o2Conc * 100.0 ./ sol ./ (pAtm - ph2o) .* (P_ATM_STD() - ph2o) .* pressureTerm;
end
