classdef test_rsk_read < matlab.unittest.TestCase
% test_rsk_read - Unit tests for RSKtools read functions.
%
% Tests RSKopen, RSKreaddata, RSKreadprofiles, and RSKfindprofiles against
% known RSK files and golden JSON reference data.

    properties (Constant)
        RSK_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools');
        GOLDEN_DATA_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'mRSKtools_data');
        MAIN_RSK = 'ful_cont_2.18.2_profiling.rsk';
        GOLDEN_RSK = 'EPd_wave_2.0.0_profiling.rsk';
        % Fixtures scoped to the RSKTOOLS-465 barometer suite. They are not
        % valid inputs for the generic "iterate every RSK" loops below: the
        % Mensor source has NULL dataset bounds (RSKreaddata returns empty)
        % and the golden carries post-processing-only content.
        EXCLUDE_RSKS = {'RBRbarometer_partial.rsk', ...
                        'RSK-13583-pre-barometer.rsk', ...
                        'RSK-13583-golden.rsk', ...
                        'baro_sl3_uncorrected_EPd_2.18.2.rsk', ...
                        'baro_sl3_corrected_EPd_2.19.0.rsk', ...
                        'baro_sl3_source_full_3.2.0.rsk', ...
                        'baro_sl4_uncorrected_full_3.3.0.rsk', ...
                        'baro_sl4_corrected_full_3.3.0.rsk', ...
                        'baro_sl4_source_full_3.2.0.rsk'};
    end

    methods (Test)

        function test_open(testCase)
        % Test RSKopen on the golden RSK and all RSK files in the test directory.

            % --- Golden RSK tests ---
            goldenPath = fullfile(testCase.RSK_DIR, testCase.GOLDEN_RSK);
            rsk = RSKopen(goldenPath);

            % Verify instrument metadata
            testCase.verifyEqual(rsk.instruments.serialID, 204571, ...
                'Golden RSK serialID should be 204571.');
            testCase.verifyTrue( ...
                contains(rsk.instruments.model, 'RBRconcerto'), ...
                'Golden RSK model should contain RBRconcerto.');

            % Verify channels exist and count is correct
            testCase.verifyTrue(numel(rsk.channels) > 0, ...
                'Golden RSK should have at least one channel.');
            testCase.verifyEqual(numel(rsk.channels), 18, ...
                'Golden RSK should have 18 channels.');

            % Verify epochs exist
            testCase.verifyTrue(isfield(rsk, 'epochs'), ...
                'Golden RSK should have an epochs field.');
            testCase.verifyTrue(~isempty(rsk.epochs), ...
                'Golden RSK epochs should not be empty.');

            % --- Generic RSK tests: open every .rsk in the directory ---
            rskFiles = dir(fullfile(testCase.RSK_DIR, '*.rsk'));
            rskFiles = rskFiles(~ismember({rskFiles.name}, testCase.EXCLUDE_RSKS));
            testCase.verifyGreaterThan(numel(rskFiles), 0, ...
                'Test directory should contain at least one RSK file.');

            for k = 1:numel(rskFiles)
                fpath = fullfile(testCase.RSK_DIR, rskFiles(k).name);
                r = RSKopen(fpath);

                testCase.verifyTrue(isfield(r, 'dbInfo') && ~isempty(r.dbInfo), ...
                    sprintf('%s: dbInfo should be non-empty.', rskFiles(k).name));
                testCase.verifyTrue(isfield(r, 'instruments') && ~isempty(r.instruments), ...
                    sprintf('%s: instruments should be non-empty.', rskFiles(k).name));
                testCase.verifyTrue(isfield(r, 'channels') && ~isempty(r.channels), ...
                    sprintf('%s: channels should be non-empty.', rskFiles(k).name));
                testCase.verifyTrue(isfield(r, 'epochs') && ~isempty(r.epochs), ...
                    sprintf('%s: epochs should be non-empty.', rskFiles(k).name));
            end
        end

        function test_readdata(testCase)
        % Test RSKreaddata on the main test RSK and all RSK files.

            % --- Main RSK tests ---
            mainPath = fullfile(testCase.RSK_DIR, testCase.MAIN_RSK);
            rsk = RSKopen(mainPath);
            rsk = RSKreaddata(rsk);

            % Verify timestamps are present
            testCase.verifyTrue(~isempty(rsk.data.tstamp), ...
                'data.tstamp should not be empty after RSKreaddata.');

            % Verify data dimensions: 56984 samples x 8 channels
            [nSamples, nChannels] = size(rsk.data.values);
            testCase.verifyEqual(nSamples, 56984, ...
                'Main RSK should have 56984 samples.');
            testCase.verifyEqual(nChannels, 8, ...
                'Main RSK should have 8 channels.');

            % --- Generic RSK tests: open + readdata for every RSK file ---
            rskFiles = dir(fullfile(testCase.RSK_DIR, '*.rsk'));
            rskFiles = rskFiles(~ismember({rskFiles.name}, testCase.EXCLUDE_RSKS));
            for k = 1:numel(rskFiles)
                fpath = fullfile(testCase.RSK_DIR, rskFiles(k).name);
                r = RSKopen(fpath);
                r = RSKreaddata(r);

                testCase.verifyTrue(isfield(r, 'data'), ...
                    sprintf('%s: should have data field after RSKreaddata.', rskFiles(k).name));
                testCase.verifyTrue(~isempty(r.data.tstamp), ...
                    sprintf('%s: data.tstamp should not be empty.', rskFiles(k).name));
                testCase.verifyTrue(~isempty(r.data.values), ...
                    sprintf('%s: data.values should not be empty.', rskFiles(k).name));
            end
        end

        function test_readprofiles(testCase)
        % Test RSKreadprofiles with specific profile selection and compare
        % against golden JSON reference data.

            mainPath = fullfile(testCase.RSK_DIR, testCase.MAIN_RSK);
            rsk = RSKopen(mainPath);
            rsk = RSKreadprofiles(rsk, 'profile', [1 2 3]);

            % 3 profiles x 2 directions (up + down) = 6 data elements
            testCase.verifyEqual(numel(rsk.data), 6, ...
                'RSKreadprofiles with 3 profiles and both directions should yield 6 data elements.');

            % Each data element should have a direction field
            for k = 1:numel(rsk.data)
                testCase.verifyTrue(isfield(rsk.data(k), 'direction'), ...
                    sprintf('data(%d) should have a direction field.', k));
                testCase.verifyTrue( ...
                    ismember(rsk.data(k).direction, {'up', 'down'}), ...
                    sprintf('data(%d).direction should be up or down.', k));
            end

            % --- Compare against golden JSON ---
            goldenFile = fullfile(testCase.GOLDEN_DATA_DIR, 'RSKreadprofiles_corrected.json');
            fid = fopen(goldenFile, 'r');
            rawJSON = fread(fid, '*char')';
            fclose(fid);
            mRSK = jsondecode(rawJSON);

            % Read all profiles from MATLAB RSKtools for full comparison
            rskAll = RSKopen(mainPath);
            rskAll = RSKreadprofiles(rskAll);

            numGoldenProfiles = numel(mRSK.data);
            testCase.verifyEqual(numel(rskAll.data), numGoldenProfiles, ...
                'Number of profile data elements should match golden JSON.');

            % Compare values for each profile by position index
            for k = 1:numGoldenProfiles
                goldenValues = mRSK.data(k).values;
                matlabValues = rskAll.data(k).values;

                % Trim to the shorter length (boundary samples may differ by 1)
                minRows = min(size(goldenValues, 1), size(matlabValues, 1));
                goldenTrimmed = goldenValues(1:minRows, :);
                matlabTrimmed = matlabValues(1:minRows, :);

                % Replace NaN with 0 for comparison (NaN ~= NaN)
                goldenTrimmed(isnan(goldenTrimmed)) = 0;
                matlabTrimmed(isnan(matlabTrimmed)) = 0;

                testCase.verifyEqual(matlabTrimmed, goldenTrimmed, ...
                    'AbsTol', 1e-6, ...
                    sprintf('Profile %d values should match golden JSON.', k));
            end
        end

        function test_readprofiles_direction(testCase)
        % Test RSKreadprofiles with direction filtering.

            mainPath = fullfile(testCase.RSK_DIR, testCase.MAIN_RSK);

            % --- Down only ---
            rskDown = RSKopen(mainPath);
            rskDown = RSKreadprofiles(rskDown, 'direction', 'down');

            for k = 1:numel(rskDown.data)
                testCase.verifyEqual(rskDown.data(k).direction, 'down', ...
                    sprintf('data(%d).direction should be down when direction=down.', k));
            end

            % --- Up only ---
            rskUp = RSKopen(mainPath);
            rskUp = RSKreadprofiles(rskUp, 'direction', 'up');

            for k = 1:numel(rskUp.data)
                testCase.verifyEqual(rskUp.data(k).direction, 'up', ...
                    sprintf('data(%d).direction should be up when direction=up.', k));
            end
        end

        function test_findprofiles(testCase)
        % Test RSKfindprofiles populates the profiles struct.

            mainPath = fullfile(testCase.RSK_DIR, testCase.MAIN_RSK);
            rsk = RSKopen(mainPath);
            rsk = RSKreaddata(rsk);
            rsk = RSKfindprofiles(rsk);

            % Verify the profiles struct is populated
            testCase.verifyTrue(isfield(rsk, 'profiles'), ...
                'RSK should have a profiles field after RSKfindprofiles.');
            testCase.verifyTrue(~isempty(rsk.profiles), ...
                'profiles should not be empty.');

            % Verify downcast fields
            testCase.verifyTrue(isfield(rsk.profiles, 'downcast'), ...
                'profiles should have a downcast field.');
            testCase.verifyTrue(isfield(rsk.profiles.downcast, 'tstart'), ...
                'profiles.downcast should have tstart.');
            testCase.verifyTrue(isfield(rsk.profiles.downcast, 'tend'), ...
                'profiles.downcast should have tend.');
            testCase.verifyTrue(~isempty(rsk.profiles.downcast.tstart), ...
                'profiles.downcast.tstart should not be empty.');

            % Verify upcast fields
            testCase.verifyTrue(isfield(rsk.profiles, 'upcast'), ...
                'profiles should have an upcast field.');
            testCase.verifyTrue(isfield(rsk.profiles.upcast, 'tstart'), ...
                'profiles.upcast should have tstart.');
            testCase.verifyTrue(isfield(rsk.profiles.upcast, 'tend'), ...
                'profiles.upcast should have tend.');
            testCase.verifyTrue(~isempty(rsk.profiles.upcast.tstart), ...
                'profiles.upcast.tstart should not be empty.');
        end

        function test_findprofiles_default_uses_pressure_schedule(testCase)
        % Default schedule selection should prefer the schedule with usable pressure data.
            t = datenum(2020, 1, 1, 0, 0, 0) + (0:119)'/86400;
            pressure2 = [linspace(0, 6, 60) linspace(6, 0, 60)]';

            channels(1).longName = 'Pressure';
            channels(1).units = 'dbar';
            channels(2).longName = 'Conductivity';
            channels(2).units = 'mS/cm';

            data1 = struct('tstamp', t, 'values', [nan(size(t)) ones(size(t))]);
            data2 = struct('tstamp', t, 'values', [pressure2 ones(size(t))]);

            rsk = struct();
            rsk.channels = channels;
            rsk.scheduleNumber = 2;
            rsk.schedules = struct('label', {'schedule1', 'schedule2'});
            rsk.dataArrays = {data1, data2};
            rsk.data = rsk.dataArrays{1};

            [rsk, hasProfile] = RSKfindprofiles(rsk);

            testCase.verifyTrue(hasProfile, ...
                'Default schedule selection should choose the schedule with usable pressure data.');
            testCase.verifyTrue(isfield(rsk, 'profiles') && ~isempty(rsk.profiles), ...
                'Profiles should be populated when the pressure-bearing schedule is selected by default.');
            testCase.verifyTrue(~isempty(rsk.profiles.downcast.tstart), ...
                'Downcast times should be populated from the selected pressure schedule.');
            testCase.verifyTrue(~isempty(rsk.profiles.upcast.tstart), ...
                'Upcast times should be populated from the selected pressure schedule.');
        end

        function test_readcalibrations(testCase)
        % RSKreadcalibrations reads the calibrations table into rsk.calibrations.
            rskPath = fullfile(testCase.RSK_DIR, testCase.MAIN_RSK);
            rsk = RSKopen(rskPath);
            rsk = RSKreadcalibrations(rsk);

            testCase.verifyTrue(isfield(rsk, 'calibrations'), ...
                'RSKreadcalibrations should populate a calibrations field.');
            testCase.verifyEqual(numel(rsk.calibrations), 15, ...
                'The main fixture has 15 calibration entries.');
            testCase.verifyTrue(isfield(rsk.calibrations, 'calibrationID'), ...
                'Each calibration entry should carry a calibrationID.');
        end

        function test_open_read_without_deployment_metadata(testCase)
        % RSKTOOLS-477: a v3.2.0 file with no deployment/epoch metadata and an empty
        % firmwareType (a Mensor barometer reference export) must open and read,
        % not crash in readpowertable nor read 0 samples. Skipped unless the fixture
        % is present (pulled from rsk-files).
            f = fullfile(testCase.RSK_DIR, 'EPd_baro_3.2.0_no_deployment.rsk');
            testCase.assumeTrue(isfile(f), ...
                'EPd_baro_3.2.0_no_deployment.rsk not present (rsk-files fixture).');
            rsk = RSKopen(f);
            rsk = RSKreaddata(rsk);
            testCase.verifyGreaterThan(size(rsk.data.values, 1), 0, ...
                'Data should be read from a file with no deployment/epoch metadata.');
            % RSKTOOLS-482: deriving sea pressure on such a file (no ATMOSPHERE
            % parameter) must fall back to the default atmospheric pressure, not
            % crash in getatmosphericpressure.
            rsk = RSKderiveseapressure(rsk);
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyTrue(any(isfinite(rsk.dataArrays{1}.values(:, SPcol))), ...
                'Sea pressure should be finite (default patm) on a no-ATMOSPHERE file.');
        end

    end
end
