classdef test_rsk_export < matlab.unittest.TestCase
% test_rsk_export - Tests for RSKtools export functions (RSK2CSV, RSK2RSK).
%
% Verifies that exported files are created, contain the expected number of
% data rows, and that round-tripped RSK data is preserved.

    properties (Constant)
        RSK_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools');
        MATLAB_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'ful_cont_2.18.2_profiling.rsk');
        GOLDEN_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'EPd_wave_2.0.0_profiling.rsk');
        MOORED_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'ful_cont_2.18.2_moor.rsk');
        GOLDEN_CSV = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'csv', 'minimal_ctd.csv');
    end

    properties
        OutputDir
    end

    methods (TestMethodSetup)
        function createTempDir(testCase)
            testCase.OutputDir = tempname;
            mkdir(testCase.OutputDir);
        end
    end

    methods (TestMethodTeardown)
        function removeTempDir(testCase)
            if isfolder(testCase.OutputDir)
                rmdir(testCase.OutputDir, 's');
            end
        end
    end

    methods (Test)

        function test_RSK2CSV(testCase)
        % Export continuous data to CSV. Verify the file exists and data
        % line count matches the number of samples.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);
            RSK2CSV(rsk, 'outputdir', testCase.OutputDir);

            csvFiles = dir(fullfile(testCase.OutputDir, '*.csv'));
            testCase.verifyGreaterThan(numel(csvFiles), 0, ...
                'RSK2CSV should produce at least one CSV file.');

            % Count data lines (skip header lines starting with '//')
            csvPath = fullfile(testCase.OutputDir, csvFiles(1).name);
            fid = fopen(csvPath, 'r');
            nDataLines = 0;
            while ~feof(fid)
                line = fgetl(fid);
                if ischar(line) && ~startsWith(strtrim(line), '//')  && ~isempty(strtrim(line))
                    nDataLines = nDataLines + 1;
                end
            end
            fclose(fid);

            expectedRows = size(rsk.data.values, 1);
            testCase.verifyEqual(nDataLines, expectedRows, ...
                'Number of CSV data lines should match the number of data samples.');
        end

        function test_RSK2CSV_channels(testCase)
        % Export CSV with a subset of channels. Verify file exists.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreaddata(rsk);
            RSK2CSV(rsk, 'channel', {'Temperature','Pressure'}, ...
                    'outputdir', testCase.OutputDir);

            csvFiles = dir(fullfile(testCase.OutputDir, '*.csv'));
            testCase.verifyGreaterThan(numel(csvFiles), 0, ...
                'RSK2CSV with channel selection should produce at least one CSV file.');
        end

        function test_RSK2RSK(testCase)
        % Round-trip test: export to RSK, re-open, and compare data.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreaddata(rsk);
            newfile = RSK2RSK(rsk, 'outputdir', testCase.OutputDir, 'suffix', 'test');

            newPath = fullfile(testCase.OutputDir, newfile);
            testCase.verifyTrue(isfile(newPath), ...
                'RSK2RSK should produce an RSK file at the expected path.');

            % Re-open the generated RSK file
            rsk2 = RSKopen(newPath);
            rsk2 = RSKreaddata(rsk2);

            % Verify channel count matches
            testCase.verifyEqual(numel(rsk2.channels), numel(rsk.channels), ...
                'Re-opened RSK should have the same number of channels.');

            % Verify data values are close (EPdesktop format writes with
            % limited decimal precision, so use a relaxed tolerance)
            testCase.verifyEqual(rsk2.data.values, rsk.data.values, ...
                'AbsTol', 1e-4, ...
                'Re-opened RSK data values should match the original within tolerance.');
        end

        function test_RSK2RSK_continuous_schedule_populated(testCase)
        % Regression: RSK2RSK must populate the mode-specific table (continuous),
        % not just set schedules.mode. An empty continuous table made Ruskin throw
        % a Schedule -> ContinuousSchedule cast on open.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreaddata(rsk);
            newfile = RSK2RSK(rsk, 'outputdir', testCase.OutputDir, 'suffix', 'sched');
            rsk2 = RSKopen(fullfile(testCase.OutputDir, newfile));

            testCase.verifyEqual(lower(rsk2.schedules(1).mode), 'continuous', ...
                'Re-opened RSK schedule mode should be continuous.');
            testCase.verifyTrue(isfield(rsk2, 'continuous') && ~isempty(rsk2.continuous), ...
                'Re-opened RSK must have a populated continuous schedule (empty continuous table -> Ruskin cast error).');
            testCase.verifyGreaterThan(double(rsk2.continuous(1).samplingPeriod), 0, ...
                'continuous.samplingPeriod should be populated.');
        end

        function test_RSK2MAT(testCase)
        % RSK2MAT returns an RBR struct (the Ruskin .mat layout) holding the
        % channel/metadata/data of the RSK. Verify the expected fields and
        % that the data block matches the source RSK.
            % RSK2MAT also writes <serial>_<model>.mat to the current folder;
            % redirect cwd to the temp OutputDir so it is cleaned up.
            testCase.applyFixture( ...
                matlab.unittest.fixtures.CurrentFolderFixture(testCase.OutputDir));
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreaddata(rsk);
            RBR = RSK2MAT(rsk);

            testCase.verifyTrue(isstruct(RBR), 'RSK2MAT should return a struct.');
            expected = {'name', 'sampleperiod', 'channelnames', 'channelunits', ...
                        'channelranging', 'starttime', 'endtime', 'coefficients', ...
                        'sampletimes', 'data'};
            for k = 1:numel(expected)
                testCase.verifyTrue(isfield(RBR, expected{k}), ...
                    sprintf('RBR struct missing field %s', expected{k}));
            end
            % One channel name per RSK channel, and the data block matches.
            testCase.verifyEqual(numel(RBR.channelnames), numel(rsk.channels), ...
                'RBR.channelnames should have one entry per RSK channel.');
            testCase.verifyEqual(RBR.data, rsk.data.values, ...
                'RBR.data should equal the source RSK data values.');
        end

        function test_CSV2RSK(testCase)
        % CSV2RSK imports a CSV whose header is "Timestamp (ms)","<chan> (<unit>)"
        % into an RSK structure. Verify channels/units/data parse correctly
        % against the known minimal_ctd.csv fixture.
            rsk = CSV2RSK(testCase.GOLDEN_CSV);

            testCase.verifyEqual(numel(rsk.channels), 3, ...
                'minimal_ctd.csv has three data channels.');
            testCase.verifyEqual({rsk.channels.longName}, ...
                {'Conductivity', 'Temperature', 'Pressure'}, ...
                'CSV2RSK should parse channel longNames from the header.');
            testCase.verifyEqual(size(rsk.data.values, 1), 3, ...
                'minimal_ctd.csv has three data rows.');
            % First data row: 1564099200000,49.5392,21.8148,95.387
            testCase.verifyEqual(rsk.data.values(1, :), [49.5392, 21.8148, 95.387], ...
                'AbsTol', 1e-4, ...
                'CSV2RSK should parse the first data row verbatim.');
        end

        function test_CSV2RSK_DDmode_nonDirectional_warns(testCase)
        % Regression (RSKTOOLS-426): CSV2RSK with 'DDmode' true on
        % non-directional data must emit the "not in DD mode" warning and
        % return a plain RSK, not throw. minimal_ctd.csv has a single sampling
        % rate (no turnaround), so slowPeriod is NaN and the cast-direction
        % code used to index an empty array (slowIdx2(end-1)) and throw
        % "Array indices must be positive integers" BEFORE the intended
        % warning could run. RSKwarning uses disp(), so the message is
        % captured from stdout with evalc (which also surfaces the pre-fix
        % crash as a test error).
            out = evalc('rsk = CSV2RSK(testCase.GOLDEN_CSV, ''DDmode'', true);');

            testCase.verifyTrue(contains(out, 'not in DD mode'), ...
                'CSV2RSK should warn that the data is not in DD mode.');

            % The returned RSK should still parse normally and must NOT have
            % been turned into a DD-mode (directional) RSK.
            testCase.verifyEqual(numel(rsk.channels), 3, ...
                'minimal_ctd.csv has three data channels.');
            testCase.verifyEqual(size(rsk.data.values, 1), 3, ...
                'minimal_ctd.csv has three data rows.');
            testCase.verifyFalse(isfield(rsk, 'directional'), ...
                'Non-DD data must not produce an RSK.directional field.');
            if isfield(rsk, 'schedules') && isfield(rsk.schedules, 'mode')
                testCase.verifyNotEqual(rsk.schedules.mode, 'ddsampling', ...
                    'Non-DD data must not be flagged as ddsampling.');
            end
        end

    end
end
