classdef test_rsk_correcttempADCcal < matlab.unittest.TestCase
% test_rsk_correcttempADCcal - Tests for the ADC self-cal-outlier routine + post-processor.
%
% Validates that routines.correcttempADCcal (Layer 1) and
% RSKcorrecttempADCcal (Layer 2) reproduce the golden despiked
% outputs EXACTLY on real RBR instrument data, and leave files with no
% confirmable once-per-minute self-cal signature unchanged.
%
% Fixtures live under tests/rsks/rsktools/magicspike/ (pulled from rsk-files by
% the Makefile): the inputs plus the <stem>_despiked.rsk golden outputs.

    properties (Constant)
        FIX = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'magicspike');
        % Files that exhibit the artifact -> each has a golden despiked output.
        DESPIKE = {'205509_20201117_0943T-cal.rsk', '232230_20230927_1303T-cal.rsk', ...
                   '238068_20250424_1655T.rsk', '238075_20250424_1645T.rsk'};
        % Files with no confirmable self-cal signature -> the routine leaves them unchanged.
        REFUSE  = {'214840_20230317_0856T-cal.rsk', '240116_20250916_1054T-Cal.rsk'};
    end

    methods (Static)
        function [time, temperature] = inputData(path)
            % Elapsed seconds + temperature from an RSK (concatenated across elements).
            rsk = RSKopen(path); rsk = RSKreaddata(rsk);
            Tcol = getchannelindex(rsk, 'Temperature');
            temperature = []; tstamp = [];
            for k = 1:numel(rsk.data)
                temperature = [temperature; rsk.data(k).values(:, Tcol)]; %#ok<AGROW>
                tstamp = [tstamp; rsk.data(k).tstamp]; %#ok<AGROW>
            end
            ms = round((tstamp - 719529) * 86400000);  % exact integer ms (avoid datenum cancellation)
            time = (ms - ms(1)) / 1000;
        end

        function v = goldenCorrected(path)
            rsk = RSKopen(path); rsk = RSKreaddata(rsk);
            idx = getchannelindex(rsk, 'Temperature Corrected');
            v = [];
            for k = 1:numel(rsk.data)
                v = [v; rsk.data(k).values(:, idx)]; %#ok<AGROW>
            end
        end

        function p = goldenPath(fix, name)
            [~, stem] = fileparts(name);
            p = fullfile(fix, [stem '_despiked.rsk']);
        end
    end

    methods (Test)
        function test_routine_matches_golden(testCase)
            for i = 1:numel(testCase.DESPIKE)
                name = testCase.DESPIKE{i};
                [time, temperature] = testCase.inputData(fullfile(testCase.FIX, name));
                [corrected, mask] = routines.correcttempADCcal(temperature, time);
                golden = testCase.goldenCorrected(testCase.goldenPath(testCase.FIX, name));
                testCase.verifyEqual(corrected, golden, ...
                    sprintf('routine output differs from golden for %s', name));
                testCase.verifyGreaterThan(sum(mask), 0);
            end
        end

        function test_routine_no_signature_unchanged(testCase)
            for i = 1:numel(testCase.REFUSE)
                name = testCase.REFUSE{i};
                [time, temperature] = testCase.inputData(fullfile(testCase.FIX, name));
                [corrected, mask] = routines.correcttempADCcal(temperature, time);
                testCase.verifyEqual(sum(mask), 0);
                testCase.verifyEqual(corrected, temperature);
            end
        end

        function test_postprocessor_matches_golden(testCase)
            for i = 1:numel(testCase.DESPIKE)
                name = testCase.DESPIKE{i};
                rsk = RSKopen(fullfile(testCase.FIX, name)); rsk = RSKreaddata(rsk);
                rawBefore = rsk.data(1).values(:, getchannelindex(rsk, 'Temperature'));
                rsk = RSKcorrecttempADCcal(rsk);
                idx = getchannelindex(rsk, 'Temperature Corrected');
                corrected = [];
                for k = 1:numel(rsk.data)
                    corrected = [corrected; rsk.data(k).values(:, idx)]; %#ok<AGROW>
                end
                golden = testCase.goldenCorrected(testCase.goldenPath(testCase.FIX, name));
                testCase.verifyEqual(corrected, golden, ...
                    sprintf('post-processor output differs from golden for %s', name));
                % The original Temperature channel is left untouched.
                testCase.verifyEqual(rsk.data(1).values(:, getchannelindex(rsk, 'Temperature')), ...
                    rawBefore);
            end
        end

        function test_postprocessor_no_signature_unchanged(testCase)
            for i = 1:numel(testCase.REFUSE)
                name = testCase.REFUSE{i};
                rsk = RSKopen(fullfile(testCase.FIX, name)); rsk = RSKreaddata(rsk);
                Tcol = getchannelindex(rsk, 'Temperature');
                rawBefore = rsk.data(1).values(:, Tcol);
                rsk = RSKcorrecttempADCcal(rsk);
                Ccol = getchannelindex(rsk, 'Temperature Corrected');
                testCase.verifyEqual(rsk.data(1).values(:, Ccol), rawBefore);
            end
        end

        function test_synthetic_and_version(testCase)
            % 1 Hz, 10 min, +1.5 mK spike at offset 30 s each minute (elapsed seconds).
            n = 600; time = (0:n-1)'; y = 10 * ones(n, 1);
            sp = find(mod((0:n-1)', 60) == 30); y(sp) = y(sp) + 1.5e-3;
            [c, m, ver] = routines.correcttempADCcal(y, time);
            testCase.verifyEqual(sum(m), numel(sp));
            testCase.verifyLessThan(max(abs(c(sp) - 10)), 1e-9);
            testCase.verifyMatches(ver, '^\d+\.\d+\.\d+$');
            % Clean data -> no signature -> returned unchanged, no error.
            [c2, m2] = routines.correcttempADCcal(10 * ones(n, 1), time);
            testCase.verifyEqual(sum(m2), 0);
            testCase.verifyEqual(c2, 10 * ones(n, 1));
        end
    end
end
