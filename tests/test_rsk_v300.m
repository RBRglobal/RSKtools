classdef test_rsk_v300 < matlab.unittest.TestCase
% test_rsk_v300 - Unit tests for RSKtools v3.0.0+ multi-schedule support.
%
% Tests RSKopen, RSKreaddata, schedule resolution, derive functions,
% post-processors, and export functions on v3.0.0 multi-schedule and
% v3.2.0 single-schedule RSK files. Ported from test_rsk_v300.py.

    properties (Constant)
        RSK_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools');
        V300_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'v300');
        V300_MULTI_RSK = 'ful_cont_3.0.0_profiling.rsk';
        V320_SINGLE_RSK = 'ful_cont_3.2.0_CPtest.rsk';
        MAIN_RSK = 'ful_cont_2.18.2_profiling.rsk';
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

        %% ===== TestOpenMetadata =====

        function test_open_v300_multi(testCase)
        % Open v3.0.0 multi-schedule file and verify metadata.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));

            % Multi-schedule: 2 schedules
            testCase.verifyEqual(rsk.scheduleNumber, 2, ...
                'v3.0.0 multi-schedule RSK should have scheduleNumber == 2.');

            % Schedules struct should have 2 entries
            testCase.verifyEqual(numel(rsk.schedules), 2, ...
                'v3.0.0 multi-schedule RSK should have 2 schedule entries.');

            % Channels should be populated
            testCase.verifyTrue(numel(rsk.channels) > 0, ...
                'v3.0.0 RSK should have at least one channel.');

            % Instrument metadata should exist
            testCase.verifyTrue(isfield(rsk, 'instruments') && ~isempty(rsk.instruments), ...
                'v3.0.0 RSK should have instruments metadata.');
        end

        function test_open_v320_single(testCase)
        % Open v3.2.0 single-schedule file and verify metadata.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));

            % Single schedule
            testCase.verifyEqual(rsk.scheduleNumber, 1, ...
                'v3.2.0 single-schedule RSK should have scheduleNumber == 1.');

            % Channels should have isMeasured/isDerived fields
            testCase.verifyTrue(numel(rsk.channels) > 0, ...
                'v3.2.0 RSK should have at least one channel.');

            for k = 1:numel(rsk.channels)
                testCase.verifyTrue(isfield(rsk.channels(k), 'isMeasured'), ...
                    sprintf('Channel %d should have isMeasured field.', k));
                testCase.verifyTrue(isfield(rsk.channels(k), 'isDerived'), ...
                    sprintf('Channel %d should have isDerived field.', k));
            end
        end

        %% ===== TestReadData =====

        function test_readdata_v300_multi(testCase)
        % Read data from v3.0.0 multi-schedule file; verify dataArrays populated.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            % dataArrays should be a cell array with 2 entries
            testCase.verifyTrue(iscell(rsk.dataArrays), ...
                'dataArrays should be a cell array.');
            testCase.verifyEqual(numel(rsk.dataArrays), 2, ...
                'dataArrays should have 2 entries for multi-schedule RSK.');

            % Both entries should have data
            testCase.verifyTrue(~isempty(rsk.dataArrays{1}.tstamp), ...
                'dataArrays{1} should have timestamps.');
            testCase.verifyTrue(~isempty(rsk.dataArrays{2}.tstamp), ...
                'dataArrays{2} should have timestamps.');
            testCase.verifyTrue(~isempty(rsk.dataArrays{1}.values), ...
                'dataArrays{1} should have values.');
            testCase.verifyTrue(~isempty(rsk.dataArrays{2}.values), ...
                'dataArrays{2} should have values.');
        end

        function test_readdata_v300_scheduleId_filtering(testCase)
        % Verify schedule filtering: correct row counts per schedule.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            % Schedule 1: 18912 rows
            nRows1 = size(rsk.dataArrays{1}.values, 1);
            testCase.verifyEqual(nRows1, 18912, ...
                'Schedule 1 should have 18912 rows.');

            % Schedule 2: 2364 rows
            nRows2 = size(rsk.dataArrays{2}.values, 1);
            testCase.verifyEqual(nRows2, 2364, ...
                'Schedule 2 should have 2364 rows.');
        end

        function test_readdata_v320(testCase)
        % Read data from v3.2.0 file; verify single dataArray entry.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            rsk = RSKreaddata(rsk);

            testCase.verifyTrue(iscell(rsk.dataArrays), ...
                'dataArrays should be a cell array.');
            testCase.verifyEqual(numel(rsk.dataArrays), 1, ...
                'v3.2.0 single-schedule should have 1 dataArray entry.');
            testCase.verifyTrue(~isempty(rsk.dataArrays{1}.tstamp), ...
                'dataArrays{1} should have timestamps.');
        end

        %% ===== TestChannels =====

        function test_duplicate_channel_naming(testCase)
        % Duplicate channel longNames should get consistent numeric suffix.
        % First instance is "Temperature", subsequent get "Temperature2", "Temperature3".
        % There should be no "Temperature1".
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));

            channelNames = {rsk.channels.longName};
            tempNames = channelNames(contains(lower(channelNames), 'temperature'));

            if numel(tempNames) > 1
                % First instance should be plain "Temperature"
                testCase.verifyTrue(ismember('Temperature', tempNames), ...
                    'First temperature channel should be named "Temperature".');
                % No "Temperature1" suffix
                testCase.verifyFalse(ismember('Temperature1', tempNames), ...
                    'No channel should be named "Temperature1".');
                % Second should be "Temperature2"
                testCase.verifyTrue(ismember('Temperature2', tempNames), ...
                    'Second temperature channel should be named "Temperature2".');
            end
        end

        %% ===== TestScheduleLabel =====

        function test_v300_schedule_has_label(testCase)
        % v3.0.0 schedules should have label populated from DB.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));

            testCase.verifyEqual(rsk.schedules(1).label, 's.CTD', ...
                'Schedule 1 label should be s.CTD.');
            testCase.verifyEqual(rsk.schedules(2).label, 's.ODO', ...
                'Schedule 2 label should be s.ODO.');
        end

        function test_v320_schedule_has_label(testCase)
        % v3.2.0 schedule should have label populated from DB.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));

            testCase.verifyEqual(numel(rsk.schedules), 1, ...
                'v3.2.0 should have 1 schedule.');
            testCase.verifyEqual(rsk.schedules(1).label, 'CCAL', ...
                'Schedule 1 label should be CCAL.');
        end

        %% ===== TestScheduleResolution (indirect via public API) =====
        % Private functions resolveschedules/resolveschedule are tested
        % indirectly through public derive/export functions.

        function test_resolve_all_via_derive(testCase)
        % resolveschedules(rsk, 'all') should process both schedules.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');

            % Both schedules should have Sea Pressure data
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, SPcol))), ...
                'Schedule 1 should have non-NaN Sea Pressure after deriving all.');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{2}.values(:, SPcol))), ...
                'Schedule 2 should have non-NaN Sea Pressure after deriving all.');
        end

        function test_resolve_single_label_via_derive(testCase)
        % resolveschedules(rsk, 's.CTD') should process only schedule 1.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 's.CTD');

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            % Schedule 1 should have valid Sea Pressure
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, SPcol))), ...
                'Schedule 1 should have non-NaN Sea Pressure.');
            % Schedule 2 should be all NaN (filled by appendnanchannel)
            testCase.verifyTrue(all(isnan(rsk.dataArrays{2}.values(:, SPcol))), ...
                'Schedule 2 should have all-NaN Sea Pressure when only s.CTD derived.');
        end

        function test_resolve_multiple_labels_via_derive(testCase)
        % resolveschedules(rsk, {'s.CTD', 's.ODO'}) should process both.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', {'s.CTD', 's.ODO'});

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, SPcol))), ...
                'Schedule 1 should have non-NaN Sea Pressure.');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{2}.values(:, SPcol))), ...
                'Schedule 2 should have non-NaN Sea Pressure.');
        end

        function test_resolve_default_via_derive(testCase)
        % resolveschedules(rsk, 'default') returns a scalar in [1,2].
        % Deriving with 'default' should succeed and process exactly one schedule.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'default');

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            % At least one schedule should have valid data
            hasValid1 = any(~isnan(rsk.dataArrays{1}.values(:, SPcol)));
            hasValid2 = any(~isnan(rsk.dataArrays{2}.values(:, SPcol)));
            testCase.verifyTrue(hasValid1 || hasValid2, ...
                'Default schedule should produce valid Sea Pressure in at least one schedule.');
        end

        function test_resolve_invalid_label_raises(testCase)
        % An invalid schedule label should produce an error.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            testCase.verifyError( ...
                @() RSKderiveseapressure(rsk, 'schedules', 'nonexistent'), ...
                'RSKtools:invalidScheduleLabel');
        end

        function test_resolve_schedule_by_label_via_despike(testCase)
        % RSKdespike with schedule='s.CTD' resolves the label and operates on
        % schedule 1 only, leaving the other schedule (s.ODO) untouched.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            Tcol = getchannelindex(rsk, 'Temperature');
            nBefore = size(rsk.dataArrays{1}.values, 1);
            odoBefore = rsk.dataArrays{2}.values(:, Tcol);

            rsk = RSKdespike(rsk, 'channel', 'Temperature', 'schedule', 's.CTD');

            testCase.verifyEqual(size(rsk.dataArrays{1}.values, 1), nBefore, ...
                'despike must preserve the sample count of the target schedule.');
            testCase.verifyTrue( ...
                isequaln(rsk.dataArrays{2}.values(:, Tcol), odoBefore), ...
                's.ODO schedule must be untouched when despiking s.CTD.');
        end

        function test_resolve_schedule_int_passthrough_via_despike(testCase)
        % RSKdespike with a numeric schedule (2) operates on schedule 2 only,
        % leaving schedule 1 untouched.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            Tcol = getchannelindex(rsk, 'Temperature');
            nBefore2 = size(rsk.dataArrays{2}.values, 1);
            ctdBefore = rsk.dataArrays{1}.values(:, Tcol);

            rsk = RSKdespike(rsk, 'channel', 'Temperature', 'schedule', 2);

            testCase.verifyEqual(size(rsk.dataArrays{2}.values, 1), nBefore2, ...
                'despike must preserve the sample count of the target schedule.');
            testCase.verifyTrue( ...
                isequaln(rsk.dataArrays{1}.values(:, Tcol), ctdBefore), ...
                'schedule 1 must be untouched when despiking schedule 2.');
        end

        function test_resolve_default_single_schedule(testCase)
        % For v320 single-schedule RSK, default should resolve to 1.
        % Verified by deriving with 'default' and checking result.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'default');

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, SPcol))), ...
                'Default schedule on single-schedule RSK should produce valid Sea Pressure.');
        end

        %% ===== TestDataArrays =====

        function test_dataArrays_multi_schedule(testCase)
        % Multi-schedule RSK should have one data array per schedule.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            testCase.verifyTrue(iscell(rsk.dataArrays), ...
                'dataArrays should be a cell array.');
            testCase.verifyEqual(numel(rsk.dataArrays), 2, ...
                'dataArrays should have 2 entries.');

            nRows1 = size(rsk.dataArrays{1}.values, 1);
            nRows2 = size(rsk.dataArrays{2}.values, 1);
            testCase.verifyEqual(nRows1, 18912, 'Schedule 1 should have 18912 rows.');
            testCase.verifyEqual(nRows2, 2364, 'Schedule 2 should have 2364 rows.');
        end

        function test_data_aliases_first(testCase)
        % rsk.data should equal rsk.dataArrays{1}.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            testCase.verifyEqual(rsk.data.tstamp, rsk.dataArrays{1}.tstamp, ...
                'rsk.data.tstamp should equal rsk.dataArrays{1}.tstamp.');
            testCase.verifyEqual(rsk.data.values, rsk.dataArrays{1}.values, ...
                'rsk.data.values should equal rsk.dataArrays{1}.values.');
        end

        function test_dataArrays_single_schedule(testCase)
        % Single-schedule RSK should have 1 element in dataArrays.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            rsk = RSKreaddata(rsk);

            testCase.verifyEqual(numel(rsk.dataArrays), 1, ...
                'Single-schedule RSK should have 1 dataArray entry.');
            testCase.verifyEqual(rsk.data.tstamp, rsk.dataArrays{1}.tstamp, ...
                'rsk.data should alias dataArrays{1}.');
        end

        %% ===== TestDeriveWithScheduleLabels =====

        function test_derive_all_schedules(testCase)
        % deriveseapressure with schedules='all' should process all schedules.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, SPcol))), ...
                'Schedule 1 should have Sea Pressure after deriving all.');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{2}.values(:, SPcol))), ...
                'Schedule 2 should have Sea Pressure after deriving all.');
        end

        function test_derive_single_label(testCase)
        % deriveseapressure with schedules='s.CTD' should only process schedule 1.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 's.CTD');

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, SPcol))), ...
                'Schedule 1 should have non-NaN Sea Pressure.');
            % Schedule 2 should be all NaN
            if size(rsk.dataArrays{2}.values, 2) >= SPcol
                testCase.verifyTrue(all(isnan(rsk.dataArrays{2}.values(:, SPcol))), ...
                    'Schedule 2 should have all-NaN Sea Pressure.');
            end
        end

        function test_derive_salinity_all(testCase)
        % derivesalinity with schedules='all' should work on multi-schedule RSK.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');
            rsk = RSKderivesalinity(rsk, 'schedules', 'all');

            salCol = getchannelindex(rsk, 'Salinity');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, salCol))), ...
                'Schedule 1 should have non-NaN Salinity.');
        end

        function test_derive_list_of_labels(testCase)
        % deriveseapressure with a list of labels should process those schedules.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', {'s.CTD', 's.ODO'});

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, SPcol))), ...
                'Schedule 1 should have Sea Pressure.');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{2}.values(:, SPcol))), ...
                'Schedule 2 should have Sea Pressure.');
        end

        %% ===== TestCalculators =====

        function test_deriveseapressure_v300(testCase)
        % Derive sea pressure on v3.0.0 multi-schedule file, verify channel exists.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyGreaterThan(SPcol, 0, ...
                'Sea Pressure channel should exist after deriving.');
        end

        function test_derivesalinity_v300(testCase)
        % Derive salinity on v3.0.0 file; should produce some non-NaN values.
        % Salinity requires sea pressure, so derive that first.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivesalinity(rsk);

            salCol = getchannelindex(rsk, 'Salinity');
            salData = rsk.dataArrays{1}.values(:, salCol);
            testCase.verifyGreaterThan(sum(~isnan(salData)), 0, ...
                'Salinity should have some non-NaN values in schedule 1.');
        end

        function test_deriveC25_v300_multi_schedule(testCase)
        % deriveC25 should create Specific Conductivity in both dataArrays.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveC25(rsk, 'schedules', 'all');

            scCol = getchannelindex(rsk, 'Specific Conductivity');
            testCase.verifyGreaterThan(scCol, 0, ...
                'Specific Conductivity channel should exist.');

            % Check both dataArrays have the column
            testCase.verifyGreaterThanOrEqual(size(rsk.dataArrays{1}.values, 2), scCol, ...
                'dataArrays{1} should have Specific Conductivity column.');
            testCase.verifyGreaterThanOrEqual(size(rsk.dataArrays{2}.values, 2), scCol, ...
                'dataArrays{2} should have Specific Conductivity column.');
        end

        %% ===== TestExport =====

        function test_RSK2CSV_v300(testCase)
        % Export v3.0.0 data to CSV, verify files created.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            RSK2CSV(rsk, 'outputdir', testCase.OutputDir);

            csvFiles = dir(fullfile(testCase.OutputDir, '*.csv'));
            testCase.verifyGreaterThan(numel(csvFiles), 0, ...
                'RSK2CSV should produce at least one CSV file.');

            % Verify at least one CSV has data rows
            csvPath = fullfile(testCase.OutputDir, csvFiles(1).name);
            fid = fopen(csvPath, 'r');
            nDataLines = 0;
            while ~feof(fid)
                line = fgetl(fid);
                if ischar(line) && ~startsWith(strtrim(line), '//') && ~isempty(strtrim(line))
                    nDataLines = nDataLines + 1;
                end
            end
            fclose(fid);
            testCase.verifyGreaterThan(nDataLines, 0, ...
                'CSV file should contain data lines.');
        end

        function test_RSK2CSV_v300_multi_schedule(testCase)
        % Export all schedules from multi-schedule file, verify multiple CSV files.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            RSK2CSV(rsk, 'outputdir', testCase.OutputDir, 'schedules', 'all');

            csvFiles = dir(fullfile(testCase.OutputDir, '*.csv'));
            testCase.verifyGreaterThanOrEqual(numel(csvFiles), 2, ...
                'Multi-schedule export should produce at least 2 CSV files.');
        end

        function test_RSK2CSV_v300_numeric_schedule(testCase)
        % Export one schedule using legacy numeric schedule input.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            RSK2CSV(rsk, 'outputdir', testCase.OutputDir, 'schedules', 1);

            csvFiles = dir(fullfile(testCase.OutputDir, '*.csv'));
            testCase.verifyEqual(numel(csvFiles), 1, ...
                'Numeric schedule input should export exactly one CSV file.');
        end

        function test_RSK2ODV_v300_numeric_schedule(testCase)
        % Export one schedule using legacy numeric schedule input.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            RSK2ODV(rsk, 'outputdir', testCase.OutputDir, 'schedules', 1);

            txtFiles = dir(fullfile(testCase.OutputDir, '*.txt'));
            testCase.verifyEqual(numel(txtFiles), 1, ...
                'Numeric schedule input should export exactly one ODV file.');
        end

        function test_RSK2RSKFULL_exists(testCase)
        % Verify RSK2RSKFULL function exists on the path.
            testCase.verifyTrue(exist('RSK2RSKFULL', 'file') > 0, ...
                'RSK2RSKFULL should exist as a function.');
        end

        function test_RSK2RSK_rejects_v3(testCase)
        % RSK2RSK is v2-only: a 3.0.0+ file must error and direct the user to
        % RSK2RSKFULL (not only when there are multiple schedules).
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            errMsg = '';
            try
                RSK2RSK(rsk, 'outputdir', tempdir, 'suffix', 'v3reject');
            catch err
                errMsg = err.message;
            end
            testCase.verifyTrue(contains(errMsg, 'RSK2RSKFULL'), ...
                'RSK2RSK must reject a 3.0.0+ schema and point to RSK2RSKFULL.');
        end

        function test_RSK2RSKFULL_preserves_db_longname(testCase)
        % Fix 2: longName written to DB must be the original DB name,
        % not the in-memory renamed version from renamechannels.
            inputpath = fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK);

            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            % Read original DB channel names directly. This must run *after*
            % RSKopen, which puts mksqlite into UTF-8 mode (via doSelect's
            % convertUTF8/DefaultCharacterSet settings). Reading before RSKopen
            % decodes non-ASCII names (e.g. "Dissolved O2" loses its U+2082
            % subscript) in the wrong encoding, which would spuriously mismatch
            % the UTF-8 output read below and make the test pass or fail
            % depending on execution order.
            RSKsqlite('open', inputpath);
            origChannels = RSKsqlite('SELECT id, longName FROM channel ORDER BY id');
            RSKsqlite('close');

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'dbname');
            outputPath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outputPath);
            outChannels = RSKsqlite('SELECT id, longName FROM channel ORDER BY id');
            RSKsqlite('close');

            % Every channel present in both should have its original DB longName
            origIds = [origChannels.id];
            outIds = [outChannels.id];
            commonIds = intersect(origIds, outIds);
            for k = 1:length(commonIds)
                cid = commonIds(k);
                origName = origChannels([origChannels.id] == cid).longName;
                outName = outChannels([outChannels.id] == cid).longName;
                testCase.verifyEqual(outName, origName, ...
                    sprintf('Channel %d longName should match original DB name.', cid));
            end
        end

        function test_RSK2RSKFULL_channel_null_safety(testCase)
        % Fix 1: Derived channels added during session must not write NULL
        % for unitPlainText or availableGains (Ruskin NullPointerException).
            inputpath = fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            % Add a new derived channel to schedule 1
            nsamples = size(rsk.dataArrays{1}(1).tstamp, 1);
            newdata(1).values = zeros(nsamples, 1);
            rsk = RSKaddchannel(rsk, 'data', newdata, 'channel', 'Velocity', 'unit', 'm/s', 'schedule', 1);
            newChanId = rsk.channels(end).channelID;

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'nullsafe');
            outputPath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outputPath);
            row = RSKsqlite('SELECT unitPlainText, availableGains, isMeasured, isDerived FROM channel WHERE id=?', newChanId);
            RSKsqlite('close');

            testCase.verifyFalse(isempty(row), 'New channel should exist in channel table.');
            testCase.verifyTrue(ischar(row.unitPlainText) && ~isempty(row.unitPlainText), ...
                'unitPlainText should be a non-empty string, not NULL.');
            testCase.verifyTrue(ischar(row.availableGains), ...
                'availableGains should be a string (possibly empty), not NULL.');
            testCase.verifyTrue(isnumeric(row.isMeasured), ...
                'isMeasured should be numeric, not NULL.');
            testCase.verifyTrue(isnumeric(row.isDerived), ...
                'isDerived should be numeric, not NULL.');
        end

        function test_RSK2RSKFULL_instrumentChannel_derived(testCase)
        % Fix 3: New derived channels must get an instrumentChannel row
        % so Ruskin's JOIN doesn't drop them.
            inputpath = fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            nsamples = size(rsk.dataArrays{1}(1).tstamp, 1);
            newdata(1).values = zeros(nsamples, 1);
            rsk = RSKaddchannel(rsk, 'data', newdata, 'channel', 'Velocity', 'unit', 'm/s', 'schedule', 1);
            newChanId = rsk.channels(end).channelID;

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'ic');
            outputPath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outputPath);
            row = RSKsqlite('SELECT instrumentId, channelId, channelOrder, channelStatus, moduleId FROM instrumentChannel WHERE channelId=?', newChanId);
            maxOrder = RSKsqlite('SELECT MAX(channelOrder) as m FROM instrumentChannel');
            RSKsqlite('close');

            testCase.verifyFalse(isempty(row), ...
                'New derived channel must have an instrumentChannel row.');
            testCase.verifyTrue(row.channelStatus == 0, ...
                'channelStatus should be 0 for derived channels.');
            testCase.verifyTrue(row.moduleId == 0, ...
                'moduleId should be 0 for derived channels.');
            testCase.verifyTrue(row.channelOrder == maxOrder.m, ...
                'New channel should have the highest channelOrder.');
        end

        function test_RSK2RSKFULL_downsample_cleanup(testCase)
        % Fix 4: dataDownsample* tables must be dropped — stale column
        % layout after channel changes causes Ruskin errors.
            inputpath = fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'ds');
            outputPath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outputPath);
            ds = RSKsqlite('SELECT name FROM sqlite_master WHERE type=''table'' AND name LIKE ''dataDownsample%''');
            caches = RSKsqlite('SELECT * FROM downsample_caches');
            RSKsqlite('close');

            testCase.verifyTrue(isempty(ds), ...
                'All dataDownsample tables should be dropped.');
            testCase.verifyTrue(isempty(caches), ...
                'downsample_caches should be empty.');
        end

        function test_RSK2RSKFULL_v320_data_schema(testCase)
        % Fix 5: v3.2.0 data table must use DOUBLE columns, WITHOUT ROWID,
        % and no FK constraints. The previous code used REAL NULL and added FKs.
            inputpath = fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'schema');
            outputPath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outputPath);
            schema = RSKsqlite('SELECT sql FROM sqlite_master WHERE type=''table'' AND name=''data''');
            indexes = RSKsqlite('SELECT name FROM sqlite_master WHERE type=''index'' AND tbl_name=''data''');
            RSKsqlite('close');

            testCase.verifyTrue(contains(schema.sql, 'DOUBLE'), ...
                'v3.2.0 data table should use DOUBLE, not REAL.');
            testCase.verifyTrue(contains(schema.sql, 'WITHOUT ROWID'), ...
                'v3.2.0 data table should be WITHOUT ROWID.');
            testCase.verifyFalse(contains(schema.sql, 'CONSTRAINT'), ...
                'v3.2.0 data table should not have FK constraints.');
            % Only auto-generated index from PRIMARY KEY should exist, no FK indexes
            fkIndexes = indexes(contains({indexes.name}, 'FK_'));
            testCase.verifyTrue(isempty(fkIndexes), ...
                'v3.2.0 data table should not have FK indexes.');
        end

        function test_RSK2RSKFULL_global_row_ids(testCase)
        % Fix 6: v3.0.0 multi-schedule data row IDs must be globally unique.
        % Without the fix, per-schedule id fields can overlap.
            inputpath = fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            % Force per-schedule IDs starting from 1 to simulate the bug
            for s = 1:rsk.scheduleNumber
                n = size(rsk.dataArrays{s}(1).id, 1);
                rsk.dataArrays{s}(1).id = (1:n)';
            end

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'ids');
            outputPath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outputPath);
            ids = RSKsqlite('SELECT id FROM data ORDER BY id');
            RSKsqlite('close');

            allIds = [ids.id]';
            testCase.verifyEqual(numel(unique(allIds)), numel(allIds), ...
                'All data row IDs must be globally unique across schedules.');
            testCase.verifyEqual(allIds, (1:numel(allIds))', ...
                'IDs should be sequential starting from 1.');
        end

        %% ===== TestChannelOrder =====

        function test_channels_have_channelOrder(testCase)
        % channelOrder should be stored on every channel in RSK.channels.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            for i = 1:length(rsk.channels)
                testCase.verifyTrue(isfield(rsk.channels, 'channelOrder'), ...
                    'channels struct should have channelOrder field.');
                testCase.verifyFalse(isempty(rsk.channels(i).channelOrder), ...
                    sprintf('Channel %d should have non-empty channelOrder.', i));
            end
        end

        function test_RSK2RSKFULL_data_columns_match_channelOrder(testCase)
        % RSK2RSKFULL should name data columns as channelXX where XX matches
        % the channel's channelOrder, not sequential 1..N.
            inputpath = fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'colorder');
            outputPath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outputPath);
            dataCols = RSKsqlite('PRAGMA table_info(data)');
            RSKsqlite('close');

            % Get channel column names from data table
            colNames = {dataCols.name};
            channelCols = colNames(~cellfun(@isempty, regexp(colNames, '^channel\d+$')));

            % Extract column numbers
            colNums = cellfun(@(c) str2double(c(8:end)), channelCols);

            % Compare with channelOrder values from RSK.channels
            expectedOrders = [rsk.channels.channelOrder];
            testCase.verifyEqual(sort(colNums), sort(expectedOrders), ...
                'Data table channel column numbers should match channelOrder values.');
        end

        %% ===== TestTemperatureRenames =====

        function test_rename_conductivity_cell_v300(testCase)
        % temp22 should be renamed to "Conductivity Cell Temperature" (not old "CT Cell").
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            idx = find(strcmpi({rsk.channels.shortName}, 'temp22'));
            testCase.verifyFalse(isempty(idx), 'v3.0.0 fixture should have temp22.');
            testCase.verifyEqual(rsk.channels(idx).longName, 'Conductivity Cell Temperature', ...
                'temp22 should be renamed to Conductivity Cell Temperature.');
        end

        function test_rename_pressure_gauge_v300(testCase)
        % temp10 should be renamed to "Pressure Gauge Temperature".
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            idx = find(strcmpi({rsk.channels.shortName}, 'temp10'));
            testCase.verifyFalse(isempty(idx), 'v3.0.0 fixture should have temp10.');
            testCase.verifyEqual(rsk.channels(idx).longName, 'Pressure Gauge Temperature', ...
                'temp10 should be renamed to Pressure Gauge Temperature.');
        end

        function test_rename_dissolved_o2_v300(testCase)
        % doxy36 should be renamed to "Dissolved O2".
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            idx = find(strcmpi({rsk.channels.shortName}, 'doxy36'));
            testCase.verifyFalse(isempty(idx), 'v3.0.0 fixture should have doxy36.');
            testCase.verifyEqual(rsk.channels(idx).longName, 'Dissolved O2', ...
                'doxy36 should be renamed to Dissolved O2.');
        end

        function test_rename_conductivity_cell_v320(testCase)
        % temp54 in v3.2.0 fixture should be "Conductivity Cell Temperature".
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            idx = find(strcmpi({rsk.channels.shortName}, 'temp54'));
            testCase.verifyFalse(isempty(idx), 'v3.2.0 fixture should have temp54.');
            testCase.verifyEqual(rsk.channels(idx).longName, 'Conductivity Cell Temperature', ...
                'temp54 should be renamed to Conductivity Cell Temperature.');
        end

        function test_rename_rinko_pre300(testCase)
        % temp01 in pre-3.0.0 fixture should be "Rinko Temperature".
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MAIN_RSK));
            idx = find(strcmpi({rsk.channels.shortName}, 'temp01'));
            testCase.verifyFalse(isempty(idx), 'Pre-3.0.0 fixture should have temp01.');
            testCase.verifyEqual(rsk.channels(idx).longName, 'Rinko Temperature', ...
                'temp01 should be renamed to Rinko Temperature.');
        end

        function test_marine_temp_not_renamed(testCase)
        % Marine temperature keys (temp14, temp51) should stay as generic "Temperature".
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            idx14 = find(strcmpi({rsk.channels.shortName}, 'temp14'));
            idx51 = find(strcmpi({rsk.channels.shortName}, 'temp51'));
            testCase.verifyEqual(rsk.channels(idx14).longName, 'Temperature', ...
                'temp14 (marine) should stay as Temperature.');
            % temp51 is the 2nd "Temperature" so it gets enumerated
            testCase.verifyTrue(strcmp(rsk.channels(idx51).longName, 'Temperature') || ...
                strcmp(rsk.channels(idx51).longName, 'Temperature2'), ...
                'temp51 (ODO marine) should be Temperature or Temperature2.');
        end

        function test_dbLongName_preserved_after_rename(testCase)
        % dbLongName should hold the original DB name, not the renamed one.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            idx = find(strcmpi({rsk.channels.shortName}, 'doxy36'));
            % Original DB name has Unicode subscript: "Dissolved O₂ concentration"
            testCase.verifyTrue(contains(rsk.channels(idx).dbLongName, char(8322)), ...
                'dbLongName should preserve Unicode subscript from original DB name.');
            testCase.verifyFalse(strcmp(rsk.channels(idx).dbLongName, rsk.channels(idx).longName), ...
                'dbLongName should differ from renamed longName.');
        end

        %% ===== TestChannelOrderDerived =====

        function test_derived_channel_gets_channelOrder_in_export(testCase)
        % Derived channels added during session should get channelOrder in
        % the instrumentChannel table when exported via RSK2RSKFULL.
            inputpath = fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            nsamples = size(rsk.dataArrays{1}(1).tstamp, 1);
            newdata(1).values = zeros(nsamples, 1);
            rsk = RSKaddchannel(rsk, 'data', newdata, 'channel', 'Velocity', 'unit', 'm/s', 'schedule', 1);
            newChanId = rsk.channels(end).channelID;

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'derivedorder');
            outputPath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outputPath);
            row = RSKsqlite('SELECT channelOrder FROM instrumentChannel WHERE channelId=?', newChanId);
            maxOrder = RSKsqlite('SELECT MAX(channelOrder) as m FROM instrumentChannel');
            RSKsqlite('close');

            testCase.verifyFalse(isempty(row), ...
                'Derived channel should have instrumentChannel row.');
            testCase.verifyTrue(row.channelOrder > 0, ...
                'Derived channel should have positive channelOrder.');
            testCase.verifyEqual(row.channelOrder, maxOrder.m, ...
                'Derived channel should have the highest channelOrder.');
        end

        function test_derived_channel_data_column_matches_channelOrder(testCase)
        % The data table column for a derived channel should use its
        % assigned channelOrder, not a sequential number.
            inputpath = fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            nsamples = size(rsk.dataArrays{1}(1).tstamp, 1);
            newdata(1).values = ones(nsamples, 1) * 42;
            rsk = RSKaddchannel(rsk, 'data', newdata, 'channel', 'Velocity', 'unit', 'm/s', 'schedule', 1);
            newChanId = rsk.channels(end).channelID;

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'derivedcol');
            outputPath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outputPath);
            icRow = RSKsqlite('SELECT channelOrder FROM instrumentChannel WHERE channelId=?', newChanId);
            colName = sprintf('channel%02d', icRow.channelOrder);
            % Verify the column exists and has data
            try
                sample = RSKsqlite(sprintf('SELECT %s FROM data LIMIT 1', colName));
                hasColumn = true;
            catch
                hasColumn = false;
            end
            RSKsqlite('close');

            testCase.verifyTrue(hasColumn, ...
                sprintf('Data table should have column %s matching derived channel channelOrder.', colName));
        end

        %% ===== TestRSK2RSKFULLRoundTrip =====

        function test_RSK2RSKFULL_roundtrip_data_integrity(testCase)
        % Export via RSK2RSKFULL, re-open, verify data values match.
            inputpath = fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'roundtrip');
            outputPath = fullfile(testCase.OutputDir, newfile);

            rsk2 = RSKopen(outputPath);
            rsk2 = RSKreaddata(rsk2);

            % Verify both schedules have data
            testCase.verifyEqual(rsk2.scheduleNumber, rsk.scheduleNumber, ...
                'Re-opened RSK should have same number of schedules.');

            for s = 1:rsk.scheduleNumber
                origValues = rsk.dataArrays{s}.values;
                newValues = rsk2.dataArrays{s}.values;

                testCase.verifyEqual(size(newValues), size(origValues), ...
                    sprintf('Schedule %d data dimensions should match.', s));

                % Compare non-NaN values with tolerance (float precision)
                mask = ~isnan(origValues) & ~isnan(newValues);
                testCase.verifyEqual(newValues(mask), origValues(mask), ...
                    'AbsTol', 1e-6, ...
                    sprintf('Schedule %d data values should match within tolerance.', s));
            end
        end

        function test_RSK2RSKFULL_roundtrip_channel_count(testCase)
        % Re-opened RSK from RSK2RSKFULL should have same channel count.
            inputpath = fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'chcount');
            outputPath = fullfile(testCase.OutputDir, newfile);

            rsk2 = RSKopen(outputPath);
            testCase.verifyEqual(length(rsk2.channels), length(rsk.channels), ...
                'Re-opened RSK should have same number of channels.');
        end

        function test_RSK2RSKFULL_v320_roundtrip(testCase)
        % v3.2.0 export should produce a re-readable file.
            inputpath = fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK);
            rsk = RSKopen(inputpath);
            rsk = RSKreaddata(rsk);

            newfile = RSK2RSKFULL(rsk, inputpath, 'outputdir', testCase.OutputDir, 'suffix', 'v320rt');
            outputPath = fullfile(testCase.OutputDir, newfile);

            rsk2 = RSKopen(outputPath);
            rsk2 = RSKreaddata(rsk2);

            testCase.verifyEqual(length(rsk2.channels), length(rsk.channels), ...
                'v3.2.0 re-opened RSK should have same channel count.');
            testCase.verifyEqual(size(rsk2.data.values), size(rsk.data.values), ...
                'v3.2.0 data dimensions should match.');
        end

        function test_pre300_channels_have_channelOrder(testCase)
        % Pre-3.0.0 files should also have channelOrder on channels.
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MAIN_RSK));
            testCase.verifyTrue(isfield(rsk.channels, 'channelOrder'), ...
                'Pre-3.0.0 channels should have channelOrder field.');
            for i = 1:length(rsk.channels)
                testCase.verifyFalse(isempty(rsk.channels(i).channelOrder), ...
                    sprintf('Pre-3.0.0 channel %d should have non-empty channelOrder.', i));
            end
        end

        %% ===== TestPostProcessWithScheduleLabels =====
        % Post-processing functions (despike, smooth) may require profiles.
        % Use try/catch and assumeTrue to skip gracefully if data is time-series.

        function test_despike_with_label(testCase)
        % RSKdespike accepts a schedule label, preserves sample count, appends
        % a log entry, and does not touch the other schedule.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            Tcol = getchannelindex(rsk, 'Temperature');
            nBefore = size(rsk.dataArrays{1}.values, 1);
            odoBefore = rsk.dataArrays{2}.values(:, Tcol);
            nLog = numel(rsk.log);

            rsk = RSKdespike(rsk, 'channel', 'Temperature', 'schedule', 's.CTD');

            testCase.verifyEqual(size(rsk.dataArrays{1}.values, 1), nBefore, ...
                'despike must preserve the sample count.');
            testCase.verifyGreaterThan(numel(rsk.log), nLog, ...
                'despike should append a log entry.');
            testCase.verifyTrue( ...
                isequaln(rsk.dataArrays{2}.values(:, Tcol), odoBefore), ...
                's.ODO schedule must be untouched when despiking s.CTD.');
        end

        function test_despike_default(testCase)
        % RSKdespike with the default schedule runs, preserves the sample
        % count, and appends a log entry.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            nBefore = size(rsk.dataArrays{1}.values, 1);
            nLog = numel(rsk.log);

            rsk = RSKdespike(rsk, 'channel', 'Temperature');

            testCase.verifyEqual(size(rsk.dataArrays{1}.values, 1), nBefore, ...
                'despike must preserve the sample count.');
            testCase.verifyGreaterThan(numel(rsk.log), nLog, ...
                'despike should append a log entry.');
            testCase.verifyTrue(getchannelindex(rsk, 'Temperature') > 0, ...
                'Temperature channel must still be present after despike.');
        end

        function test_smooth_with_label(testCase)
        % RSKsmooth accepts a schedule label: it low-pass filters the target
        % schedule (altering its values) and leaves the other schedule untouched.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            Tcol = getchannelindex(rsk, 'Temperature');
            nBefore = size(rsk.dataArrays{1}.values, 1);
            ctdBefore = rsk.dataArrays{1}.values(:, Tcol);
            odoBefore = rsk.dataArrays{2}.values(:, Tcol);

            rsk = RSKsmooth(rsk, 'channel', 'Temperature', 'schedule', 's.CTD');

            testCase.verifyEqual(size(rsk.dataArrays{1}.values, 1), nBefore, ...
                'smooth must preserve the sample count.');
            testCase.verifyFalse( ...
                isequaln(rsk.dataArrays{1}.values(:, Tcol), ctdBefore), ...
                'smooth must alter the s.CTD temperature values.');
            testCase.verifyTrue( ...
                isequaln(rsk.dataArrays{2}.values(:, Tcol), odoBefore), ...
                's.ODO schedule must be untouched when smoothing s.CTD.');
        end

        %% ===== TestMultiScheduleIntegration =====

        function test_full_derive_workflow(testCase)
        % Full derive workflow: seapressure -> salinity -> depth on all schedules.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');
            rsk = RSKderivesalinity(rsk, 'schedules', 'all');
            rsk = RSKderivedepth(rsk, 'schedules', 'all');

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            depthCol = getchannelindex(rsk, 'Depth');

            for i = 1:rsk.scheduleNumber
                testCase.verifyGreaterThanOrEqual(size(rsk.dataArrays{i}.values, 2), SPcol, ...
                    sprintf('Schedule %d should have Sea Pressure column.', i));
                testCase.verifyGreaterThanOrEqual(size(rsk.dataArrays{i}.values, 2), depthCol, ...
                    sprintf('Schedule %d should have Depth column.', i));
            end
        end

        function test_addchannel_multischedule_pads_other_schedules(testCase)
        % Adding a channel to one schedule should pad the others with NaN.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            newdata.values = ones(size(rsk.dataArrays{1}.values, 1), 1);
            rsk = RSKaddchannel(rsk, 'data', newdata, ...
                                'channel', 'test_multi_channel', ...
                                'unit', '1', ...
                                'schedule', 1);

            col = getchannelindex(rsk, 'test_multi_channel');
            testCase.verifyGreaterThanOrEqual(size(rsk.dataArrays{1}.values, 2), col, ...
                'Selected schedule should contain the new channel column.');
            testCase.verifyGreaterThanOrEqual(size(rsk.dataArrays{2}.values, 2), col, ...
                'Non-target schedules should be padded to include the new channel column.');
            testCase.verifyEqual(rsk.dataArrays{1}.values(:, col), ones(size(rsk.dataArrays{1}.values, 1), 1), ...
                'Selected schedule should contain the requested channel values.');
            testCase.verifyTrue(all(isnan(rsk.dataArrays{2}.values(:, col))), ...
                'Non-target schedules should be padded with NaN values.');
        end

        function test_derive_then_export(testCase)
        % Derive, then export a specific schedule to CSV.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');
            RSK2CSV(rsk, 'outputdir', testCase.OutputDir, 'schedules', 's.ODO');

            csvFiles = dir(fullfile(testCase.OutputDir, '*.csv'));
            testCase.verifyEqual(numel(csvFiles), 1, ...
                'Exporting single schedule should produce 1 CSV file.');

            % Verify the CSV has data
            csvPath = fullfile(testCase.OutputDir, csvFiles(1).name);
            fid = fopen(csvPath, 'r');
            nLines = 0;
            while ~feof(fid)
                fgetl(fid);
                nLines = nLines + 1;
            end
            fclose(fid);
            testCase.verifyGreaterThan(nLines, 10, ...
                'Exported CSV should have header/metadata plus data lines.');
        end

        function test_single_schedule_backward_compat(testCase)
        % v320 single-schedule file should work with all default arguments.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            rsk = RSKreaddata(rsk);

            % All derive functions should work without specifying schedule
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderivedepth(rsk);

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            salCol = getchannelindex(rsk, 'Salinity');
            depthCol = getchannelindex(rsk, 'Depth');

            testCase.verifyGreaterThan(SPcol, 0, ...
                'Sea Pressure channel should exist.');
            testCase.verifyGreaterThan(salCol, 0, ...
                'Salinity channel should exist.');
            testCase.verifyGreaterThan(depthCol, 0, ...
                'Depth channel should exist.');
        end

        %% ===== TestDeriveSeapressurePatm =====

        function test_scalar_patm_all_schedules(testCase)
        % Scalar patm=10.0 should apply to all schedules.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'patm', 10.0, 'schedules', 'all');

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            for i = 1:rsk.scheduleNumber
                testCase.verifyGreaterThanOrEqual(size(rsk.dataArrays{i}.values, 2), SPcol, ...
                    sprintf('Schedule %d should have Sea Pressure column with patm=10.0.', i));
                testCase.verifyTrue(any(~isnan(rsk.dataArrays{i}.values(:, SPcol))), ...
                    sprintf('Schedule %d Sea Pressure should have non-NaN values.', i));
            end
        end

        function test_none_patm_uses_default(testCase)
        % patm not specified should auto-detect or use default 10.1325.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 's.CTD');

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, SPcol))), ...
                'Sea Pressure should have non-NaN values with default patm.');
        end

        %% ===== TestChannelDuplicateNaming =====

        function test_v300_no_temp1_suffix(testCase)
        % No "Temperature1" should exist; should have "Temperature", "Temperature2".
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));

            channelNames = {rsk.channels.longName};

            % No Temperature1
            testCase.verifyFalse(ismember('Temperature1', channelNames), ...
                'No channel should be named "Temperature1".');

            % Should have plain "Temperature"
            testCase.verifyTrue(ismember('Temperature', channelNames), ...
                'Should have a channel named "Temperature".');

            % If duplicates exist, should have "Temperature2"
            tempCount = sum(contains(lower(channelNames), 'temperature'));
            if tempCount > 1
                testCase.verifyTrue(ismember('Temperature2', channelNames), ...
                    'Should have a channel named "Temperature2".');
            end
        end

        %% ===== TestOldSchemaBackwardCompat =====

        function test_old_schema_derive_defaults(testCase)
        % Old 2.18.2 file: derive chain should work with all defaults.
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MAIN_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderivedepth(rsk);

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            salCol = getchannelindex(rsk, 'Salinity');
            depthCol = getchannelindex(rsk, 'Depth');

            testCase.verifyTrue(any(~isnan(rsk.data.values(:, SPcol))), ...
                'Old schema: Sea Pressure should have non-NaN values.');
            testCase.verifyTrue(any(~isnan(rsk.data.values(:, salCol))), ...
                'Old schema: Salinity should have non-NaN values.');
            testCase.verifyTrue(any(~isnan(rsk.data.values(:, depthCol))), ...
                'Old schema: Depth should have non-NaN values.');
        end

        function test_old_schema_dataArrays(testCase)
        % Old file should have dataArrays{1}, and rsk.data == dataArrays{1}.
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MAIN_RSK));
            rsk = RSKreaddata(rsk);

            testCase.verifyTrue(iscell(rsk.dataArrays), ...
                'Old schema should have dataArrays as cell array.');
            testCase.verifyEqual(numel(rsk.dataArrays), 1, ...
                'Old schema should have 1 dataArray entry.');
            testCase.verifyEqual(rsk.data.tstamp, rsk.dataArrays{1}.tstamp, ...
                'Old schema: rsk.data should equal rsk.dataArrays{1}.');
            testCase.verifyEqual(rsk.data.values, rsk.dataArrays{1}.values, ...
                'Old schema: rsk.data.values should equal rsk.dataArrays{1}.values.');
        end

        %% ===== Schedule Resolution Edge Cases =====

        function test_resolve_default_warns_on_fallback(testCase)
        % When no C or T data, default should still resolve to 1 with a warning.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            % Wipe all channel values to NaN so fallback triggers
            for s = 1:rsk.scheduleNumber
                rsk.dataArrays{s}.values(:,:) = NaN;
            end

            % Should not error — falls back to schedule 1
            rsk = RSKderiveseapressure(rsk, 'schedules', 'default');
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyGreaterThan(SPcol, 0);
        end

        function test_resolve_empty_label_raises(testCase)
        % Empty string label should raise an error.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            testCase.verifyError( ...
                @() RSKderiveseapressure(rsk, 'schedules', ''), ...
                'RSKtools:invalidScheduleLabel');
        end

        function test_resolve_case_sensitive(testCase)
        % Labels are case-sensitive — 'S.CTD' != 's.CTD'.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            testCase.verifyError( ...
                @() RSKderiveseapressure(rsk, 'schedules', 'S.CTD'), ...
                'RSKtools:invalidScheduleLabel');
        end

        %% ===== Option D Sync =====

        function test_option_d_sync_after_derive(testCase)
        % After deriving, rsk.data should reflect dataArrays{1}.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);

            testCase.verifyEqual(rsk.data.tstamp, rsk.dataArrays{1}.tstamp, ...
                'After derive, data.tstamp should equal dataArrays{1}.tstamp.');
            testCase.verifyEqual(size(rsk.data.values, 2), size(rsk.dataArrays{1}.values, 2), ...
                'After derive, data.values column count should match dataArrays{1}.');
        end

        function test_option_d_sync_after_postprocess(testCase)
        % After post-processing, rsk.data should reflect dataArrays{1}.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            % Smooth modifies dataArrays{scheduleId} — verify sync
            rsk = RSKsmooth(rsk, 'channel', 'Temperature', 'schedule', 's.CTD');
            testCase.verifyEqual(rsk.data.tstamp, rsk.dataArrays{1}.tstamp, ...
                'After smooth, data.tstamp should equal dataArrays{1}.tstamp.');
        end

        function test_option_d_sync_after_readprofiles(testCase)
        % After RSKreadprofiles, rsk.data should reflect dataArrays{1}.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreadprofiles(rsk);

            testCase.verifyTrue(isfield(rsk.dataArrays{1}, 'direction'), ...
                'dataArrays{1} should have direction field after readprofiles.');
            testCase.verifyTrue(isfield(rsk.data, 'direction'), ...
                'rsk.data should have direction field after readprofiles.');
            testCase.verifyEqual(numel(rsk.data), numel(rsk.dataArrays{1}), ...
                'rsk.data element count should match dataArrays{1}.');
        end

        %% ===== Derive Edge Cases =====

        function test_derive_schedule1_only_in_multischedule(testCase)
        % Deriving for schedule 1 only should still use data from other
        % schedules to fill NaN values (schedule-1 guard fix).
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 's.CTD');
            rsk = RSKderivesalinity(rsk, 'schedules', 's.CTD');

            salCol = getchannelindex(rsk, 'Salinity');
            testCase.verifyTrue(any(~isnan(rsk.dataArrays{1}.values(:, salCol))), ...
                'Salinity should have non-NaN values even when deriving schedule 1 only.');
        end

        function test_derive_does_not_modify_other_schedule_data(testCase)
        % Deriving for one label should not change data values in other schedules
        % (except NaN padding for new channel columns).
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            original_s2_values = rsk.dataArrays{2}.values;
            original_s2_ncols = size(original_s2_values, 2);

            rsk = RSKderiveseapressure(rsk, 'schedules', 's.CTD');

            % Schedule 2 original columns should be untouched
            testCase.verifyEqual(rsk.dataArrays{2}.values(:, 1:original_s2_ncols), ...
                original_s2_values, ...
                'Deriving on s.CTD should not modify existing data in schedule 2.');
        end

        function test_derive_all_produces_same_channel_count(testCase)
        % After deriving for all schedules, both should have the same number of columns.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');
            rsk = RSKderivesalinity(rsk, 'schedules', 'all');

            testCase.verifyEqual( ...
                size(rsk.dataArrays{1}.values, 2), ...
                size(rsk.dataArrays{2}.values, 2), ...
                'All schedules should have the same number of columns after deriving for all.');
        end

        %% ===== Post-Processing Edge Cases =====

        function test_postprocess_default_on_single_schedule(testCase)
        % On a single-schedule RSK, 'default' should resolve to 1 without error.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            rsk = RSKreaddata(rsk);

            % Default should work without specifying a schedule
            rsk = RSKsmooth(rsk, 'channel', 'Temperature');
            testCase.verifyTrue(true);
        end

        function test_postprocess_accepts_integer_passthrough(testCase)
        % Internal int passthrough: passing numeric 1 as schedule should work.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKsmooth(rsk, 'channel', 'Temperature', 'schedule', 1);
            testCase.verifyTrue(true);
        end

        function test_postprocess_invalid_label_raises(testCase)
        % Invalid label for post-processing should error.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            testCase.verifyError( ...
                @() RSKsmooth(rsk, 'channel', 'Temperature', 'schedule', 'nonexistent'), ...
                'RSKtools:invalidScheduleLabel');
        end

        %% ===== RSKaddchannel Edge Cases =====

        function test_addchannel_default_on_single_schedule(testCase)
        % On single-schedule, 'default' should work (resolves to 1).
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            rsk = RSKreaddata(rsk);

            newdata.values = ones(size(rsk.dataArrays{1}.values, 1), 1);
            rsk = RSKaddchannel(rsk, 'data', newdata, 'channel', 'TestCh', 'unit', '1');
            col = getchannelindex(rsk, 'TestCh');
            testCase.verifyGreaterThan(col, 0);
        end

        function test_addchannel_default_on_multischedule_raises(testCase)
        % On multi-schedule, 'default' should error — must specify explicitly.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            newdata.values = ones(size(rsk.dataArrays{1}.values, 1), 1);
            testCase.verifyError( ...
                @() RSKaddchannel(rsk, 'data', newdata, 'channel', 'TestCh', 'unit', '1'), ...
                '');
        end

        %% ===== RSKremovecasts =====

        function test_removecasts_all_schedules(testCase)
        % RSKremovecasts should remove from all schedules at once.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreadprofiles(rsk);

            nBefore1 = numel(rsk.dataArrays{1});
            nBefore2 = numel(rsk.dataArrays{2});

            rsk = RSKremovecasts(rsk, 'direction', 'up');

            % Both schedules should have fewer elements
            testCase.verifyLessThanOrEqual(numel(rsk.dataArrays{1}), nBefore1);
            testCase.verifyLessThanOrEqual(numel(rsk.dataArrays{2}), nBefore2);

            % Remaining casts should all be downcasts
            for ndx = 1:numel(rsk.dataArrays{1})
                testCase.verifyEqual(rsk.dataArrays{1}(ndx).direction, 'down');
            end

            % rsk.data should be synced
            testCase.verifyEqual(numel(rsk.data), numel(rsk.dataArrays{1}));
        end

        %% ===== RSKcreate =====

        function test_rskcreate_has_dataArrays(testCase)
        % RSKcreate should produce dataArrays and label fields.
            tstamp = (datenum(2024,1,1):1/86400:datenum(2024,1,1,0,1,0))';
            values = rand(numel(tstamp), 2);
            rsk = RSKcreate('tstamp', tstamp, 'values', values, ...
                            'channel', {'Temperature', 'Pressure'}, ...
                            'unit', {'C', 'dbar'});

            testCase.verifyTrue(isfield(rsk, 'dataArrays'), ...
                'RSKcreate should produce dataArrays field.');
            testCase.verifyTrue(iscell(rsk.dataArrays));
            testCase.verifyEqual(numel(rsk.dataArrays), 1);
            testCase.verifyEqual(rsk.data.tstamp, rsk.dataArrays{1}.tstamp);
            testCase.verifyTrue(isfield(rsk.schedules, 'label'), ...
                'RSKcreate schedules should have label field.');
        end

        %% ===== CSV Export Edge Cases =====

        function test_csv_export_single_schedule_no_suffix(testCase)
        % Single-schedule RSK CSV export should not have _schedule1 suffix.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            rsk = RSKreaddata(rsk);
            RSK2CSV(rsk, 'outputdir', testCase.OutputDir);

            csvFiles = dir(fullfile(testCase.OutputDir, '*.csv'));
            testCase.verifyEqual(numel(csvFiles), 1);
            testCase.verifyFalse(contains(csvFiles(1).name, '_schedule'), ...
                'Single-schedule CSV should not have _schedule suffix.');
        end

        function test_csv_export_multischedule_has_suffix(testCase)
        % Multi-schedule CSV should be suffixed with the sanitized schedule
        % label (never the numeric id). Fixture labels are 's.CTD' and 's.ODO',
        % sanitized to 's_CTD' and 's_ODO'.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            RSK2CSV(rsk, 'outputdir', testCase.OutputDir);

            csvFiles = dir(fullfile(testCase.OutputDir, '*.csv'));
            testCase.verifyEqual(numel(csvFiles), 2);
            names = sort({csvFiles.name});
            testCase.verifyTrue(contains(names{1}, '_schedule_s_CTD'), ...
                'First CSV should have _schedule_s_CTD suffix.');
            testCase.verifyTrue(contains(names{2}, '_schedule_s_ODO'), ...
                'Second CSV should have _schedule_s_ODO suffix.');
        end

        %% ===== Multi-Schedule Data Integrity =====

        function test_schedules_have_different_timestamps(testCase)
        % Different schedules should have non-identical timestamp sets.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            ts1 = rsk.dataArrays{1}.tstamp;
            ts2 = rsk.dataArrays{2}.tstamp;
            testCase.verifyFalse(isequal(ts1, ts2), ...
                'Different schedules should have different timestamps.');
        end

        function test_schedule_data_not_cross_contaminated(testCase)
        % Each schedule's data should come from its own schedule only.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            % Schedule 1 has specific row count
            testCase.verifyEqual(numel(rsk.dataArrays{1}.tstamp), 18912);
            testCase.verifyEqual(numel(rsk.dataArrays{2}.tstamp), 2364);

            % Row counts should not be swapped or mixed
            testCase.verifyNotEqual(numel(rsk.dataArrays{1}.tstamp), ...
                                   numel(rsk.dataArrays{2}.tstamp));
        end

        function test_timestamps_sorted_within_schedules(testCase)
        % Timestamps should be monotonically non-decreasing within each schedule.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            for s = 1:rsk.scheduleNumber
                ts = rsk.dataArrays{s}.tstamp;
                testCase.verifyTrue(all(diff(ts) >= 0), ...
                    sprintf('Schedule %d timestamps should be sorted.', s));
            end
        end

        %% ===== getscheduleslist backward compat =====

        function test_getscheduleslist_legacy_minus1(testCase)
        % getscheduleslist with -1 (legacy) should return all schedules.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            % Derive with no schedule specified should default to 'all'
            rsk = RSKderiveseapressure(rsk);
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            for s = 1:rsk.scheduleNumber
                testCase.verifyGreaterThanOrEqual(size(rsk.dataArrays{s}.values, 2), SPcol);
            end
        end

        %% ===== Multiple derive calls =====

        function test_derive_idempotent(testCase)
        % Calling derive twice should not error or corrupt data.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);
            vals1 = rsk.dataArrays{1}.values;

            rsk = RSKderiveseapressure(rsk);
            vals2 = rsk.dataArrays{1}.values;

            SPcol = getchannelindex(rsk, 'Sea Pressure');
            testCase.verifyEqual(vals1(:, SPcol), vals2(:, SPcol), ...
                'Deriving sea pressure twice should produce identical results.');
        end

        function test_derive_depth_requires_seapressure(testCase)
        % derivedepth should work after deriveseapressure on multi-schedule.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');
            rsk = RSKderivedepth(rsk, 'schedules', 'all');

            depthCol = getchannelindex(rsk, 'Depth');
            for s = 1:rsk.scheduleNumber
                testCase.verifyGreaterThanOrEqual(size(rsk.dataArrays{s}.values, 2), depthCol);
            end
        end

        %% ===== RSKreadprofiles multi-schedule =====

        function test_readprofiles_populates_all_schedules(testCase)
        % RSKreadprofiles should populate dataArrays for all schedules.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreadprofiles(rsk);

            testCase.verifyEqual(numel(rsk.dataArrays), rsk.scheduleNumber);
            for s = 1:rsk.scheduleNumber
                testCase.verifyTrue(isfield(rsk.dataArrays{s}, 'direction'), ...
                    sprintf('Schedule %d should have direction field.', s));
                testCase.verifyTrue(isfield(rsk.dataArrays{s}, 'profilenumber'), ...
                    sprintf('Schedule %d should have profilenumber field.', s));
            end
        end

        function test_readprofiles_data_synced(testCase)
        % After RSKreadprofiles, rsk.data should be synced to dataArrays{1}.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreadprofiles(rsk);

            testCase.verifyEqual(numel(rsk.data), numel(rsk.dataArrays{1}));
            if numel(rsk.data) > 0
                testCase.verifyEqual(rsk.data(1).tstamp, rsk.dataArrays{1}(1).tstamp);
            end
        end

        %% ===== v320 specific =====

        function test_v320_channels_have_isMeasured(testCase)
        % v3.2.0 channels should have isMeasured/isDerived from nature field.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            for i = 1:numel(rsk.channels)
                testCase.verifyTrue(isfield(rsk.channels, 'isMeasured'), ...
                    'v320 channels should have isMeasured field.');
                testCase.verifyTrue(isfield(rsk.channels, 'isDerived'), ...
                    'v320 channels should have isDerived field.');
            end
        end

        function test_v320_readdata_single_schedule(testCase)
        % v3.2.0 single-schedule should have dataArrays{1} with data.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V320_SINGLE_RSK));
            rsk = RSKreaddata(rsk);

            testCase.verifyEqual(rsk.scheduleNumber, 1);
            testCase.verifyEqual(numel(rsk.dataArrays), 1);
            testCase.verifyTrue(numel(rsk.dataArrays{1}.tstamp) > 0, ...
                'v320 should have data after readdata.');
        end

        %% ===== dataArrays column cell shape =====

        function test_dataArrays_is_column_cell(testCase)
        % dataArrays should be a column cell (Nx1), not a row cell (1xN).
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            sz = size(rsk.dataArrays);
            testCase.verifyEqual(sz(2), 1, ...
                'dataArrays should be a column cell (Nx1).');
            testCase.verifyEqual(sz(1), rsk.scheduleNumber, ...
                'dataArrays should have scheduleNumber rows.');
        end

        % ===== Strict sea-pressure / salinity dependency policy =====
        % Sea pressure: absent -> auto-derive + warning; all-NaN -> error.
        % Salinity: absent or all-NaN -> error (never auto-derived).
        % On v3.x the derived columns are pre-created all-NaN, so dependents
        % must be derived in order: deriveseapressure -> derivesalinity -> ...

        function test_seapressure_allnan_errors_v300(testCase)
        % v3.x: sea_pressure exists but is all-NaN -> derivesalinity errors.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            testCase.assumeTrue(channelallnan(rsk, 'Sea Pressure'), ...
                'fixture precondition: sea pressure all-NaN at read');
            threw = false;
            try
                RSKderivesalinity(rsk);
            catch ME
                threw = true;
                testCase.verifyTrue(contains(ME.message, 'Sea Pressure'), ME.message);
            end
            testCase.verifyTrue(threw, 'derivesalinity should error on all-NaN sea pressure');
        end

        function test_salinity_allnan_errors_v300(testCase)
        % v3.x: salinity all-NaN -> a salinity-dependent derive errors.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);   % satisfy the sea-pressure guard
            testCase.assumeTrue(channelallnan(rsk, 'Salinity'), ...
                'fixture precondition: salinity all-NaN before derive');
            threw = false;
            try
                RSKderivesoundspeed(rsk);
            catch ME
                threw = true;
                testCase.verifyTrue(contains(ME.message, 'Salinity'), ME.message);
            end
            testCase.verifyTrue(threw, 'derivesoundspeed should error on all-NaN salinity');
        end

        function test_ordered_derivation_succeeds_v300(testCase)
        % v3.x: seapressure -> salinity -> dependents succeeds, non-NaN out.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderivesoundspeed(rsk);
            ssCol = getchannelindex(rsk, 'Speed of Sound');
            testCase.verifyFalse(channelallnan(rsk, 'Speed of Sound'), ...
                'speed of sound should be populated after ordered derivation');
            testCase.verifyGreaterThan(ssCol, 0);
        end

        function test_seapressure_absent_warns_and_derives(testCase)
        % v2.x full: sea pressure ABSENT -> derivesalinity warns + auto-derives it.
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MAIN_RSK));
            rsk = RSKreaddata(rsk);
            testCase.assumeFalse( ...
                any(strcmpi({rsk.channels.longName}, 'Sea Pressure')), ...
                'fixture precondition: sea pressure absent at read');
            % RSKwarning uses disp(), so capture stdout to verify the warning.
            out = evalc('rsk = RSKderivesalinity(rsk);');
            testCase.verifyTrue(contains(out, 'Sea Pressure'), ...
                'expected an auto-derive warning mentioning Sea Pressure');
            testCase.verifyTrue( ...
                any(strcmpi({rsk.channels.longName}, 'Sea Pressure')), ...
                'sea pressure should have been auto-derived');
            testCase.verifyTrue( ...
                any(strcmpi({rsk.channels.longName}, 'Salinity')), ...
                'salinity should have been derived');
        end

        function test_salinity_absent_errors(testCase)
        % v2.x full: salinity ABSENT -> a salinity-dependent derive errors.
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MAIN_RSK));
            rsk = RSKreaddata(rsk);
            testCase.assumeFalse( ...
                any(strcmpi({rsk.channels.longName}, 'Salinity')), ...
                'fixture precondition: salinity absent at read');
            threw = false;
            try
                RSKderivesoundspeed(rsk);
            catch ME
                threw = true;
                testCase.verifyTrue(contains(ME.message, 'Salinity'), ME.message);
            end
            testCase.verifyTrue(threw, 'derivesoundspeed should error on absent salinity');
        end

        function test_deriveO2_overwrites_not_appends_v300(testCase)
        % Regression: deriveO2 must reuse the existing concentration channel
        % (identified by its descriptive name / unit class, NOT shortName)
        % and overwrite it in place, rather than appending a redundant
        % 'Dissolved O2N' duplicate. This matches pyrsktools (16 -> 16
        % channels). The fixture stores concentration in 'µmol/L' (micro
        % sign), which the old ASCII-only unit match failed to recognise,
        % producing a spurious extra channel.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivesalinity(rsk);

            n0 = numel(rsk.channels);

            % Concentration: reuse + overwrite the existing concentration
            % channel, do not append a duplicate.
            rsk = RSKderiveO2(rsk, 'toDerive', 'concentration');
            testCase.verifyEqual(numel(rsk.channels), n0, ...
                'deriveO2 concentration should overwrite the existing channel, not append a duplicate.');

            % Saturation: same, on the converse channel.
            rsk = RSKderiveO2(rsk, 'toDerive', 'saturation');
            testCase.verifyEqual(numel(rsk.channels), n0, ...
                'deriveO2 saturation should overwrite the existing channel, not append a duplicate.');

            % Idempotent re-runs -- still no new channels.
            rsk = RSKderiveO2(rsk, 'toDerive', 'concentration');
            rsk = RSKderiveO2(rsk, 'toDerive', 'saturation');
            testCase.verifyEqual(numel(rsk.channels), n0, ...
                'Re-running deriveO2 should not accumulate channels.');
        end

        function test_deriveseapressure_per_schedule_patm_v300(testCase)
        % GAP 2 parity with pyRSKtools: patm may be a cell array with one
        % entry per schedule, so each schedule uses its own atmospheric
        % pressure. Verify by equivalence: deriving all schedules with a
        % per-schedule cell {p1, p2, ...} gives, for each schedule, the same
        % sea pressure as deriving that schedule alone with its scalar patm.
            rsk0 = RSKreaddata(RSKopen( ...
                fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK)));
            n = rsk0.scheduleNumber;
            labels = {rsk0.schedules.label};
            p = 10 + (1:n);   % distinct atmospheric pressure per schedule

            rskCell = RSKderiveseapressure(rsk0, 'patm', num2cell(p), 'schedules', 'all');
            SPc = getchannelindex(rskCell, 'Sea Pressure');

            for s = 1:n
                rskScalar = RSKderiveseapressure(rsk0, 'patm', p(s), 'schedules', labels{s});
                SPs = getchannelindex(rskScalar, 'Sea Pressure');
                for d = 1:numel(rskCell.dataArrays{s})
                    a = rskCell.dataArrays{s}(d).values(:, SPc);
                    b = rskScalar.dataArrays{s}(d).values(:, SPs);
                    testCase.verifyEqual(a, b, 'AbsTol', 1e-9, ...
                        sprintf('schedule %d: per-schedule cell patm should match its scalar patm', s));
                end
            end

            % A cell whose length does not match the schedule count errors.
            testCase.verifyError( ...
                @() RSKderiveseapressure(rsk0, 'patm', {10}, 'schedules', 'all'), ...
                ?MException, 'mismatched cell length should error');

            % A single variable patm vector with multiple schedules errors.
            if n > 1
                testCase.verifyError( ...
                    @() RSKderiveseapressure(rsk0, 'patm', [10 11 12], 'schedules', 'all'), ...
                    ?MException, 'a single patm vector with multiple schedules should error');
            end
        end

        function test_RSK2MAT_v300_multi_schedule_sampleperiod(testCase)
        % Multi-schedule RSK2MAT must write a matched per-schedule field
        % triplet (sampleperiodN/sampletimesN/dataN) onto the returned RBR
        % struct. Before the fix, sampleperiod2 was written to the local input
        % copy (RSK.sampleperiod2) instead of RBR, so RBR had data2 and
        % sampletimes2 but was MISSING sampleperiod2 -> this fails pre-fix and
        % passes post-fix.
            % RSK2MAT also writes <serial>_<model>.mat to the current folder;
            % redirect cwd to the temp OutputDir so it is cleaned up.
            testCase.applyFixture( ...
                matlab.unittest.fixtures.CurrentFolderFixture(testCase.OutputDir));

            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);

            % Sanity: this fixture is genuinely multi-schedule.
            testCase.assertEqual(rsk.scheduleNumber, 2, ...
                'Fixture should be a 2-schedule v3.0.0 file.');

            RBR = RSK2MAT(rsk);

            testCase.verifyTrue(isstruct(RBR), 'RSK2MAT should return a struct.');

            % Schedule 1 base fields.
            testCase.verifyTrue(isfield(RBR, 'sampleperiod'), ...
                'RBR should have sampleperiod for schedule 1.');
            testCase.verifyTrue(isfield(RBR, 'data'), ...
                'RBR should have data for schedule 1.');

            % The data loop already writes data2/sampletimes2; the bug is the
            % MISSING sampleperiod2 for the second schedule.
            testCase.verifyTrue(isfield(RBR, 'data2'), ...
                'RBR should have data2 for the second schedule.');
            testCase.verifyTrue(isfield(RBR, 'sampletimes2'), ...
                'RBR should have sampletimes2 for the second schedule.');
            testCase.verifyTrue(isfield(RBR, 'sampleperiod2'), ...
                'RBR should have sampleperiod2 (regression: was written to the RSK input copy, not RBR).');

            % sampleperiod2 must equal readsamplingperiod for schedule 2 and be
            % a positive scalar (in seconds).
            expectedSP2 = readsamplingperiod(rsk, 2);
            testCase.verifyEqual(RBR.sampleperiod2, expectedSP2, 'AbsTol', 1e-12, ...
                'RBR.sampleperiod2 should equal readsamplingperiod(rsk, 2).');
            testCase.verifyTrue(isscalar(RBR.sampleperiod2) && RBR.sampleperiod2 > 0, ...
                'RBR.sampleperiod2 should be a positive scalar sampling period in seconds.');
        end

    end
end
