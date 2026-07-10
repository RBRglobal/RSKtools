function RSK = readstandardtablesv300(RSK)
    % readstandardtablesv300 - Read standard tables that are populated in rsk files (v3.0.0 or later).
    %
    % Syntax:  [RSK] = readstandardtablesv300(RSK)
    %
    % Opens standard tables that are populated in rsk file. These tables are
    % channels, epochs, schedules and instruments. There is a significant schema change
    % from v3.0.0. This function is to accommodate this change and supports both
    % schema version 3.0.0 and 3.2.0.
    %
    % Channels are read via a JOIN with instrumentChannel, ordered by
    % channelOrder. The channelOrder field is stored on each channel for use
    % by RSK2RSKFULL when mapping channels to data table columns. An
    % unfiltered copy of instrumentChannels is saved before
    % removenonmarinechannels filters hidden/derived channels, so that
    % RSKreaddata can properly map data columns to the remaining channels.
    %
    % Inputs:
    %    RSK - Structure opened using RSKopen.m.
    %
    % Outputs:
    %    RSK - Structure containing the standard tables.
    %
    % See also: RSKopen.
    %
    % Author: RBR Ltd. Ottawa ON, Canada
    % email: support@rbr-global.com
    % Website: www.rbr-global.com
    % Last revision: 2026-04-09


    p = inputParser;
    addRequired(p, 'RSK', @isstruct);
    parse(p, RSK)

    RSK = p.Results.RSK;

    scheduleNumber = doSelect(RSK, 'SELECT COUNT(*) FROM schedule');
    RSK.scheduleNumber = scheduleNumber.COUNT___;

    % read instrument table
    instrument_query = ['SELECT id as instrumentID,'...
                            'serialId as serialID,'...
                            'model,'...
                            'firmwareVersion,'...
                            'firmwareType,'...
                            'partNumber '...
                            'from instrument'];

    RSK.instruments = doSelect(RSK, instrument_query);

    % read channel tables
    RSK.instrumentChannels = doSelect(RSK, ['SELECT instrumentId as instrumentID,'...
                                            'channelId as channelID,'...
                                            'channelOrder,'...
                                            'channelStatus '...
                                            'FROM instrumentChannel']);
    
    % Check which fields exist in the channel table
    channelColumns = doSelect(RSK, 'PRAGMA table_info(channel)');
    hasIsMeasured = any(strcmp({channelColumns.name}, 'isMeasured'));
    hasIsDerived = any(strcmp({channelColumns.name}, 'isDerived'));
    hasNature = any(strcmp({channelColumns.name}, 'nature'));
    hasAvailableGains = any(strcmp({channelColumns.name}, 'availableGains'));
    
    % Build channel query based on available fields
    channelQuery = ['SELECT c.id as channelID,'...
                    'c.longName as longName,'...
                    'c.unit as units, '...
                    'c.shortName as shortName,'...
                    'c.longNamePlainText as longNamePlainText,'...
                    'c.unitPlainText as unitsPlainText,'...
                    'ic.channelOrder as channelOrder'];
    
    if hasIsMeasured
        channelQuery = [channelQuery ',c.isMeasured as isMeasured'];
    end
    if hasIsDerived
        channelQuery = [channelQuery ',c.isDerived as isDerived'];
    end
    if hasAvailableGains
        channelQuery = [channelQuery ',c.availableGains as availableGains'];
    end
    
    channelQuery = [channelQuery ' FROM instrumentChannel ic '... 
                    'JOIN channel c ON ic.channelId = c.id '...
                    'ORDER by ic.channelOrder'];
    
    RSK.channels = doSelect(RSK, channelQuery);
    
    % If nature field exists but not isMeasured/isDerived, derive them from nature
    if hasNature && (~hasIsMeasured || ~hasIsDerived)
        channelNature = doSelect(RSK, ['SELECT c.nature '...
                            'FROM instrumentChannel ic '... 
                            'JOIN channel c ON ic.channelId = c.id '...
                            'ORDER by ic.channelOrder']);
        
        if ~isempty(channelNature) && isfield(channelNature, 'nature')
            for i = 1:length(channelNature)
                if ~isempty(channelNature(i).nature)
                    RSK.channels(i).isMeasured = strcmpi(channelNature(i).nature, 'measured');
                    RSK.channels(i).isDerived = strcmpi(channelNature(i).nature, 'derived');
                else
                    RSK.channels(i).isMeasured = 1;
                    RSK.channels(i).isDerived = 0;
                end
            end
        end
    elseif ~hasIsMeasured || ~hasIsDerived
        % If neither nature nor isMeasured/isDerived exist, set defaults
        for i = 1:length(RSK.channels)
            if ~hasIsMeasured
                RSK.channels(i).isMeasured = 1;
            end
            if ~hasIsDerived
                RSK.channels(i).isDerived = 0;
            end
        end
    end
    
    % Save unfiltered instrumentChannels before filtering
    % This is needed by RSKreaddata to properly map data table columns to channels
    if isfield(RSK, 'instrumentChannels')
        RSK.instrumentChannels_unfiltered = RSK.instrumentChannels;
    end
    
    RSK = removenonmarinechannels(RSK);
    RSK = renamechannels(RSK);

    % read epoch table
    RSK.epochs = doSelect(RSK, 'select id as deploymentID,startTime/1.0 as startTime, endTime/1.0 as endTime from dataset');
    % A file with no deployment metadata (e.g. a barometer reference export) has a
    % dataset row whose startTime/endTime are NULL, so RSK.epochs exists but its
    % times are empty. Fall back to the wide default window in that case too -- not
    % only when the dataset row is absent -- otherwise RSKreaddata's time-window
    % filter reads nothing (RSKTOOLS-477).
    if ~isempty(RSK.epochs) && ~isempty(RSK.epochs.startTime) && ~isempty(RSK.epochs.endTime)
        RSK.epochs.startTime = rsktime2datenum(RSK.epochs.startTime);
        RSK.epochs.endTime = rsktime2datenum(RSK.epochs.endTime);
    else
        RSKwarning('This RSK has no valid deployment/epoch start/end time; reading the entire table. Pass explicit t1/t2 to RSKreaddata to bound the read.');
        RSK.epochs = struct('startTime', datenum(1970,1,1,0,0,0),'endTime', datenum(2200,1,1,0,0,0));
    end

    % read schedule table
    % Check if label column exists in schedule table
    scheduleColumns = doSelect(RSK, 'PRAGMA table_info(schedule)');
    hasScheduleLabel = any(strcmp({scheduleColumns.name}, 'label'));

    if hasScheduleLabel
        RSK.schedules = doSelect(RSK, ['SELECT s.id as scheduleID,'...
                                        's.instrumentId as instrumentID,'...
                                        's.mode as mode,'...
                                        'd.gate as gate,'...
                                        's.label as label '...
                                        'FROM schedule s '...
                                        'JOIN dataset d ON s.datasetId = d.id ']);
    else
        RSK.schedules = doSelect(RSK, ['SELECT s.id as scheduleID,'...
                                        's.instrumentId as instrumentID,'...
                                        's.mode as mode,'...
                                        'd.gate as gate '...
                                        'FROM schedule s '...
                                        'JOIN dataset d ON s.datasetId = d.id ']);
        % Add empty label field for old schema files
        for i = 1:length(RSK.schedules)
            RSK.schedules(i).label = '';
        end
    end

    % read deployment/dataset table
    % Check which fields exist in the dataset table
    datasetColumns = doSelect(RSK, 'PRAGMA table_info(dataset)');
    hasInstrumentStatus = any(strcmp({datasetColumns.name}, 'instrumentStatus'));
    hasLoggerStatus = any(strcmp({datasetColumns.name}, 'loggerStatus'));
    hasLabel = any(strcmp({datasetColumns.name}, 'label'));
    hasName = any(strcmp({datasetColumns.name}, 'name'));
    
    % Build query based on available fields
    if hasInstrumentStatus
        statusField = 'instrumentStatus as loggerStatus';
    elseif hasLoggerStatus
        statusField = 'loggerStatus as loggerStatus';
    else
        statusField = 'NULL as loggerStatus';
    end
    
    if hasLabel
        nameField = 'label as name';
    elseif hasName
        nameField = 'name as name';
    else
        nameField = 'NULL as name';
    end
    
    RSK.deployments = doSelect(RSK,['SELECT id as deploymentID,'...
                                    'instrumentId as instrumentID,'...
                                    'comment,'...
                                    statusField ', '...
                                    'instrumentTimeDrift as loggerTimeDrift, '...
                                    'timeOfDownload, '...
                                    nameField ', '...
                                    'dataStorage '...
                                    'FROM dataset']);
    
    sampleSize = doSelect(RSK,'SELECT COUNT(*) FROM data');                                     
    RSK.deployments.sampleSize = sampleSize.COUNT___;
    RSK.deployments.loggerInitialStatus= nan;                   
    RSK = readpowertable(RSK);



    %% Nested function reading power table
    function RSK = readpowertable(RSK)
        if ~isempty(doSelect(RSK, 'SELECT name FROM sqlite_master WHERE type="table" AND name="power"')) && ...
        ~isempty(RSK.instruments) && isfield(RSK.instruments, 'firmwareType') && ~isempty(RSK.instruments.firmwareType) && RSK.instruments.firmwareType > 103;
            RSK.power = doSelect(RSK, 'select * from power'); 
            if ~isempty(RSK.power) && RSK.power.internalBatteryType == -1; 
                RSK.power = rmfield(RSK.power, {'internalBatteryType','internalBatteryCapacity','internalEnergyUsed'}); 
            end
            if ~isempty(RSK.power) && RSK.power.externalBatteryType == -1; 
                RSK.power = rmfield(RSK.power, {'externalBatteryType','externalBatteryCapacity','externalEnergyUsed'}); 
            end
        end
    end

end