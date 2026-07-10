classdef test_rsk_inairO2calibration < matlab.unittest.TestCase
% test_rsk_inairO2calibration - Tests for the in-air ODO calibration routine + post-processor.
%
% Mirrors the pyrsktools test suite (test_routines / test_rsk_post_processors /
% test_inair_synthetic): the routine (Layer 1) is checked by round trip, a Python
% numeric cross-check, and edge cases; the wrapper (Layer 2) is checked end-to-end
% on the real EcoCTD file and on synthetic CTD+ODO deployments with a known gain
% (saturation path, concentration+CTD, no-conductivity/PSAL=35, multi-window
% drift), plus the error/edge cases. The wrapper's file-local helpers
% (comp2uncomp, window detection, fit/apply) are not directly callable, so they
% are exercised through these synthetic wrapper cases.

    properties (Constant)
        FIX = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools');
        ECOCTD = 'EcoCTD_066098_20211030_0101.rsk';
    end

    methods (Static)
        % --- inlined SCOR WG 142 helpers, to build inputs for a known gain ---
        function s = solubility(temp, sal)
            scaT = log((298.15 - temp) ./ (273.15 + temp));
            tcorr = 44.6596 * exp(2.00907 + 3.22014 * scaT + 4.05010 * scaT.^2 ...
                + 4.94457 * scaT.^3 - 2.56847e-1 * scaT.^4 + 3.88767 * scaT.^5);
            scorr = exp(sal .* (-6.24523e-3 - 7.37614e-3 * scaT - 1.03410e-2 * scaT.^2 ...
                - 8.17083e-3 * scaT.^3) - 4.88682e-7 * sal.^2);
            s = tcorr .* scorr;
        end

        function p = ph2o(temp, sal)
            tAbs = temp + 273.15;
            p = 1013.25 * exp(24.4543 - 67.4509 * (100 ./ tAbs) ...
                - 4.8489 * log(tAbs / 100) - 5.44e-4 * sal);
        end

        function s = satForGain(g, temp, patm, rh)
            XO2 = 0.20946; PSTD = 1013.25;
            po2air = XO2 * (patm * 100 - (rh / 100) * test_rsk_inairO2calibration.ph2o(temp, 0));
            s = 100 * po2air / (g * XO2 * (PSTD - test_rsk_inairO2calibration.ph2o(temp, 0)));
        end

        function c = concForGain(g, temp, patm, rh)
            c = test_rsk_inairO2calibration.satForGain(g, temp, patm, rh) / 100 ...
                * test_rsk_inairO2calibration.solubility(temp, 0);
        end

        function f = fcs(sal, temp)
            % Firmware salinity-compensation factor (matches comp2uncomp's Fcs).
            ts = log((298.15 - temp) ./ (273.15 + temp));
            f = exp(sal .* (-6.24097e-3 - 6.93498e-3 * ts - 6.90358e-3 * ts.^2 ...
                - 4.29155e-3 * ts.^3) - 3.1168e-7 * sal.^2);
        end

        function rsk = makeDeployment(segs, o2kind, withCond, fwPsal)
            % segs: M-by-3 cell {kind, n, gain}; 'water' rows use gain NaN.
            temp = 15; patm = 10.1325; rh = 80;
            kinds = {}; gains = [];
            for i = 1:size(segs, 1)
                kinds = [kinds; repmat(segs(i, 1), segs{i, 2}, 1)]; %#ok<AGROW>
                gains = [gains; repmat(segs{i, 3}, segs{i, 2}, 1)]; %#ok<AGROW>
            end
            N = numel(kinds);
            cond = zeros(N, 1); pres = zeros(N, 1); o2v = zeros(N, 1); depth = 0;
            for i = 1:N
                if strcmp(kinds{i}, 'air')
                    cond(i) = 0.0005; pres(i) = patm;
                    if strcmp(o2kind, 'saturation')
                        o2v(i) = test_rsk_inairO2calibration.satForGain(gains(i), temp, patm, rh);
                    else
                        o2v(i) = test_rsk_inairO2calibration.concForGain(gains(i), temp, patm, rh) ...
                            * test_rsk_inairO2calibration.fcs(fwPsal, temp);
                    end
                else
                    cond(i) = 42; depth = depth + 0.5; pres(i) = patm + depth;
                    if strcmp(o2kind, 'saturation'), o2v(i) = 95; else, o2v(i) = 250; end
                end
            end
            tstamp = datenum(2021, 10, 30, 0, 0, 0) + (0:N-1)' / 86400;
            if strcmp(o2kind, 'saturation'), o2unit = '%'; else, o2unit = 'umol/l'; end
            if withCond
                ch = {'Conductivity', 'Temperature', 'Rinko Temperature', 'Pressure', 'Dissolved O2'};
                un = {'mS/cm', 'degC', 'degC', 'dbar', o2unit};
                vals = [cond, temp * ones(N, 1), temp * ones(N, 1), pres, o2v];
            else
                ch = {'Temperature', 'Rinko Temperature', 'Pressure', 'Dissolved O2'};
                un = {'degC', 'degC', 'dbar', o2unit};
                vals = [temp * ones(N, 1), temp * ones(N, 1), pres, o2v];
            end
            rsk = RSKcreate('tstamp', tstamp, 'values', vals, 'channel', ch, 'unit', un);
            rsk = RSKderiveseapressure(rsk);
            if withCond, rsk = RSKderivesalinity(rsk); end
        end

        function r = recoveredRatio(rsk)
            % Per-sample corrected/raw ratio for whichever corrected channel exists.
            ln = {rsk.channels.longName};
            if any(strcmp(ln, 'Dissolved O2 saturation corrected'))
                rawC = getchannelindex(rsk, 'Dissolved O2');
                corrC = getchannelindex(rsk, 'Dissolved O2 saturation corrected');
            else
                rawC = getchannelindex(rsk, 'Dissolved O2');
                corrC = getchannelindex(rsk, 'Dissolved O2 concentration corrected');
            end
            raw = rsk.data.values(:, rawC); corr = rsk.data.values(:, corrC);
            m = isfinite(raw) & isfinite(corr) & raw ~= 0;
            r = corr(m) ./ raw(m);
        end

        function rsk = preparedEco(path)
            rsk = RSKopen(path); rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk); rsk = RSKderivesalinity(rsk);
        end

        function obj = suppressWarn()
            % Suppress the routine's S=0 warning for the lifetime of the caller
            % (the returned onCleanup restores the prior state when it is destroyed).
            ws = warning('off', 'RSKtools:inairO2calibration:salinityUncompensated');
            obj = onCleanup(@() warning(ws));
        end
    end

    methods (Test)
        % ============================ routine ============================== %
        function test_routine_recovers_known_gain(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            for temp = [2 15 28]
                for patm = [9.9 10.1325 10.4]
                    for rh = [0 50 100]
                        for g = [0.85 1.0 1.07 1.25]
                            conc = repmat(test_rsk_inairO2calibration.concForGain(g, temp, patm, rh), 8, 1);
                            gain = routines.inairO2calibration(conc, repmat(temp, 8, 1), patm, rh);
                            testCase.verifyEqual(gain, g, 'AbsTol', 1e-9, ...
                                sprintf('T=%g patm=%g rh=%g g=%g', temp, patm, rh, g));
                        end
                    end
                end
            end
        end

        function test_routine_matches_python(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            o2 = [220; 250; 280; 310]; temp = [8; 14; 19; 25];
            [g, cc, sc, gs, pa] = routines.inairO2calibration(o2, temp, 10.05, 72.0);
            testCase.verifyEqual(g, 1.2058720216123897, 'AbsTol', 1e-9);
            testCase.verifyEqual(cc, [265.29184475472573; 301.46800540309744; ...
                337.64416605146914; 373.8203266998408], 'AbsTol', 1e-8);
            testCase.verifyEqual(sc, [71.68059301568414; 93.60400562060981; ...
                116.47479616067486; 144.76415987657927], 'AbsTol', 1e-8);
            testCase.verifyEqual(gs, [1.6734764106438982; 1.2833884631242145; ...
                1.033111105303007; 0.8335121073784395], 'AbsTol', 1e-9);
            testCase.verifyEqual(pa, [208.89118778585598; 208.09898907386625; ...
                207.19634540922635; 205.73283465889406], 'AbsTol', 1e-8);
        end

        function test_routine_gain_scales_inversely(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            conc = repmat(test_rsk_inairO2calibration.concForGain(1.0, 15, 10.1325, 80), 6, 1);
            g1 = routines.inairO2calibration(conc, repmat(15, 6, 1), 10.1325, 80);
            g2 = routines.inairO2calibration(2 * conc, repmat(15, 6, 1), 10.1325, 80);
            testCase.verifyEqual(g2, g1 / 2, 'AbsTol', 1e-9);
        end

        function test_routine_ignores_zero_dropout(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            gZero = routines.inairO2calibration([250; 250; 0; 250; 250], 15 * ones(5, 1), 10.1325, 80);
            gClean = routines.inairO2calibration([250; 250; 250; 250], 15 * ones(4, 1), 10.1325, 80);
            testCase.verifyTrue(isfinite(gZero));
            testCase.verifyEqual(gZero, gClean, 'AbsTol', 1e-9);
            gNan = routines.inairO2calibration([0; 0; 0], 15 * ones(3, 1), 10.1325, 80);
            testCase.verifyTrue(isnan(gNan));
        end

        function test_routine_warns_and_versions(testCase)
            testCase.verifyWarning(@() routines.inairO2calibration([250; 260], [15; 15], 10.1325, 80), ...
                'RSKtools:inairO2calibration:salinityUncompensated');
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            [~, ~, ~, ~, ~, ver] = routines.inairO2calibration([250; 260], [15; 15], 10.1325, 80);
            testCase.verifyMatches(ver, '^\d+\.\d+\.\d+$');
        end

        function test_routine_length_mismatch_errors(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            testCase.verifyError(@() routines.inairO2calibration([250; 260; 270], [15; 15], 10.1325, 80), ...
                'RSKtools:inairO2calibration:badInput');
        end

        % ===================== wrapper (synthetic) ========================= %
        function test_wrapper_synth_recovers_gain(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            for g = [0.92 1.0 1.08]
                rsk = test_rsk_inairO2calibration.makeDeployment( ...
                    {'air', 200, g; 'water', 400, NaN}, 'saturation', true, 0);
                rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325);
                ratio = test_rsk_inairO2calibration.recoveredRatio(rsk);
                testCase.verifyTrue(all(abs(ratio - ratio(1)) < 1e-9));
                testCase.verifyEqual(ratio(1), g, 'AbsTol', 1e-4, sprintf('g=%g', g));
            end
        end

        function test_wrapper_concentration_only_ctd(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            rsk = test_rsk_inairO2calibration.makeDeployment( ...
                {'air', 200, 1.05; 'water', 400, NaN}, 'concentration', true, 0);
            rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325);
            ratio = test_rsk_inairO2calibration.recoveredRatio(rsk);
            testCase.verifyEqual(ratio(1), 1.05, 'AbsTol', 1e-4);
        end

        function test_wrapper_no_conductivity_psal35(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            rsk = test_rsk_inairO2calibration.makeDeployment( ...
                {'air', 60, 1.05; 'water', 200, NaN}, 'concentration', false, 35);
            ws = rsk.data.tstamp(5);
            rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325, 'window_start', ws);
            ratio = test_rsk_inairO2calibration.recoveredRatio(rsk);
            testCase.verifyEqual(ratio(1), 1.05, 'AbsTol', 1e-4);
        end

        function test_wrapper_no_conductivity_warns(testCase)
            rsk = test_rsk_inairO2calibration.makeDeployment( ...
                {'air', 60, 1.0; 'water', 200, NaN}, 'concentration', false, 35);
            ws = rsk.data.tstamp(5);
            testCase.verifyWarning(@() RSKinairO2calibration(rsk, 'humidity', 80, ...
                'patm', 10.1325, 'window_start', ws), 'RSKtools:RSKinairO2calibration:noSalinity');
        end

        function test_wrapper_multi_window_linear_drift(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            gains = [1.00 1.02 1.04 1.06];
            segs = {}; for i = 1:4, segs = [segs; {'air', 20, gains(i)}; {'water', 40, NaN}]; end %#ok<AGROW>
            rsk = test_rsk_inairO2calibration.makeDeployment(segs, 'saturation', true, 0);
            % window_start at the 2nd sample of each in-air segment
            starts = []; pos = 0;
            for i = 1:size(segs, 1)
                if strcmp(segs{i, 1}, 'air'), starts(end+1) = rsk.data.tstamp(pos + 2); end %#ok<AGROW>
                pos = pos + segs{i, 2};
            end
            rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325, 'window_start', starts);
            ratio = test_rsk_inairO2calibration.recoveredRatio(rsk);
            testCase.verifyGreaterThan(max(ratio) - min(ratio), 0.01);  % drift applied
            testCase.verifyGreaterThan(ratio(end), ratio(1));           % increasing
        end

        function test_wrapper_linear_gain_clamped_outside_windows(testCase)
            % RSKTOOLS-482: with two windows clustered near the start followed
            % by a long tail, the drift line must be held constant at its
            % endpoint gains outside the fitted window span, not extrapolated
            % across the record (which would drive the correction to garbage).
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            segs = {'air', 20, 1.00; 'water', 20, NaN; ...
                    'air', 20, 1.02; 'water', 300, NaN};
            rsk = test_rsk_inairO2calibration.makeDeployment(segs, 'saturation', true, 0);
            % window_start at the 2nd sample of each in-air segment.
            starts = []; pos = 0;
            for i = 1:size(segs, 1)
                if strcmp(segs{i, 1}, 'air'), starts(end+1) = rsk.data.tstamp(pos + 2); end %#ok<AGROW>
                pos = pos + segs{i, 2};
            end
            rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325, 'window_start', starts);
            % ratio == gain(t_clamped) per sample, so clamping bounds it to the
            % fitted window gains [1.00, 1.02] instead of running away in the tail.
            ratio = test_rsk_inairO2calibration.recoveredRatio(rsk);
            testCase.verifyLessThan(max(ratio), 1.02 + 1e-3);
            testCase.verifyGreaterThan(min(ratio), 1.00 - 1e-3);
            % The long tail after the last window is held constant (flat).
            tail = ratio(end-99:end);
            testCase.verifyLessThan(max(tail) - min(tail), 1e-9);
        end

        function test_wrapper_no_pressure_uses_patm(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            rsk = test_rsk_inairO2calibration.makeDeployment( ...
                {'air', 60, 1.05; 'water', 200, NaN}, 'concentration', false, 35);
            ws = rsk.data.tstamp(5);
            % drop the Pressure channel
            pc = getchannelindex(rsk, 'Pressure');
            rsk.channels(pc) = [];
            rsk.dataArrays{1}(1).values(:, pc) = [];
            rsk.data = rsk.dataArrays{1};
            rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325, 'window_start', ws);
            ratio = test_rsk_inairO2calibration.recoveredRatio(rsk);
            testCase.verifyEqual(ratio(1), 1.05, 'AbsTol', 1e-4);
        end

        function test_wrapper_all_nan_window_raises(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            rsk = test_rsk_inairO2calibration.makeDeployment( ...
                {'air', 200, 1.05; 'water', 400, NaN}, 'saturation', true, 0);
            oc = getchannelindex(rsk, 'Dissolved O2');
            % NaN the whole in-air O2 so the window is all-NaN regardless of which
            % points the >= MIN_SAMPLE_GAP_S subsample keeps.
            rsk.dataArrays{1}(1).values(1:200, oc) = NaN;
            rsk.data = rsk.dataArrays{1};
            testCase.verifyError(@() RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325), ...
                ?MException);
        end

        function test_wrapper_patm_list_mismatch_raises(testCase)
            cleanup = test_rsk_inairO2calibration.suppressWarn(); %#ok<NASGU>
            rsk = test_rsk_inairO2calibration.makeDeployment( ...
                {'air', 200, 1.0; 'water', 400, NaN}, 'saturation', true, 0);
            testCase.verifyError(@() RSKinairO2calibration(rsk, 'humidity', 80, 'patm', [10.1 10.2]), ...
                ?MException);  % 1 auto window, 2 patm values
        end

        function test_wrapper_missing_o2_raises(testCase)
            tstamp = datenum(2021, 10, 30) + (0:99)' / 86400;
            vals = [ones(100, 1) * 42, 15 * ones(100, 1), 15 * ones(100, 1), 10.1325 * ones(100, 1)];
            rsk = RSKcreate('tstamp', tstamp, 'values', vals, ...
                'channel', {'Conductivity', 'Temperature', 'Rinko Temperature', 'Pressure'}, ...
                'unit', {'mS/cm', 'degC', 'degC', 'dbar'});
            rsk = RSKderiveseapressure(rsk); rsk = RSKderivesalinity(rsk);
            testCase.verifyError(@() RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325), ...
                ?MException);
        end

        % ===================== wrapper (EcoCTD fixture) ==================== %
        function test_wrapper_ecoctd_auto(testCase)
            path = fullfile(testCase.FIX, testCase.ECOCTD);
            testCase.assumeTrue(isfile(path), 'EcoCTD fixture not pulled from rsk-files');
            rsk = test_rsk_inairO2calibration.preparedEco(path);
            rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325);
            ratio = test_rsk_inairO2calibration.recoveredRatio(rsk);
            testCase.verifyEqual(ratio(1), 1.0324901544, 'AbsTol', 1e-3);  % matches pyRSKtools exactly (parity verified)
            testCase.verifyTrue(all(abs(ratio - ratio(1)) < 1e-9));
            testCase.verifyTrue(any(strcmp({rsk.channels.longName}, ...
                'Dissolved O2 concentration corrected')));
        end

        function test_wrapper_window_start(testCase)
            path = fullfile(testCase.FIX, testCase.ECOCTD);
            testCase.assumeTrue(isfile(path), 'EcoCTD fixture not pulled from rsk-files');
            rsk = test_rsk_inairO2calibration.preparedEco(path);
            ws = rsk.data.tstamp(1) + 64 / 86400;
            rsk = RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325, 'window_start', ws);
            corrCol = getchannelindex(rsk, 'Dissolved O2 saturation corrected');
            testCase.verifyTrue(any(isfinite(rsk.data.values(:, corrCol))));
            testCase.verifyTrue(any(contains(rsk.log(:, 2), 'inairO2calibration')));
        end

        function test_wrapper_auto_requires_salinity(testCase)
            path = fullfile(testCase.FIX, testCase.ECOCTD);
            testCase.assumeTrue(isfile(path), 'EcoCTD fixture not pulled from rsk-files');
            rsk = RSKopen(path); rsk = RSKreaddata(rsk);  % no salinity derived
            testCase.verifyError(@() RSKinairO2calibration(rsk, 'humidity', 80, 'patm', 10.1325), ...
                ?MException);
        end
    end
end
