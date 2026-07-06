function RSK = readstandardtables(RSK)

% readstandardtables - Read standard tables that are populated in rsk files.
%
% Syntax:  [RSK] = readstandardtables(RSK)
%
% Opens standard tables that are populated in rsk file. These tables are
% channels, epochs, schedules, deployments and instruments. Also reads the
% barometer/barometerData tables (gated on table presence, so both Ruskin's v2
% 2.19.0 files and v3 3.3.0+ load) and the channelGroup family tables
% (schema 3.2.0+) when present; the corresponding fields default to empty for
% files without these tables.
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
% Last revision: 2026-06-11


p = inputParser;
addRequired(p, 'RSK', @isstruct);
parse(p, RSK)

RSK = p.Results.RSK;


RSK.dbInfo = doSelect(RSK, 'select * from dbInfo');

if ~isfield(RSK.dbInfo,'type')
    RSK.dbInfo.type = 'full';
end

RSK.scheduleNumber = 1;

version = RSK.dbInfo.version;
if str2double(version(1)) >= 3
    RSK = readstandardtablesv300(RSK);
else
    % check if instrumentID is present (old versions of RSK did not include
    % instrumentID)
    instrumentstblcolumns=doSelect(RSK,'PRAGMA table_info(''instruments'')');
    if (isempty(find(strcmp({instrumentstblcolumns.name},'instrumentID')==1, 1)))
        RSK.instruments = doSelect(RSK, 'select * from instruments');
    else
        RSK.instruments = doSelect(RSK, 'select * from instruments ORDER by instrumentID limit 1');
    end

    RSK = readchannels(RSK);

    RSK.epochs = doSelect(RSK, 'select deploymentID,startTime/1.0 as startTime, endTime/1.0 as endTime from epochs');
    if ~isempty(RSK.epochs)
        RSK.epochs.startTime = rsktime2datenum(RSK.epochs.startTime);
        RSK.epochs.endTime = rsktime2datenum(RSK.epochs.endTime);
    else
        RSK.epochs = struct('startTime', datenum(1900,1,1,0,0,0),'endTime', datenum(2100,1,1,0,0,0));  
    end

    RSK.schedules = doSelect(RSK, 'select * from schedules');
    RSK.deployments = doSelect(RSK, 'select * from deployments');
    RSK = readpowertable(RSK);
end

RSK = readbarometertables(RSK);
RSK = readchannelgrouptables(RSK);

%% Nested function reading barometer tables (v2 2.19.0 and v3 3.3.0+)
function RSK = readbarometertables(RSK)
    % Imported barometer metadata and time series (RSKTOOLS-465). Probe
    % sqlite_master so that older files without these tables still open
    % cleanly with empty defaults. barometerData timestamps are kept as
    % raw UTC milliseconds (exact doubles), NOT converted to datenum.
    RSK.barometer = [];
    RSK.barometerData = [];
    tables = doSelect(RSK, ['SELECT name FROM sqlite_master WHERE type="table" '...
                            'AND name IN ("barometer","barometerData")']);
    if isempty(tables) || ~all(ismember({'barometer','barometerData'}, {tables.name}))
        return
    end
    barometer = doSelect(RSK, ['SELECT id,'...
                               'serialId,'...
                               'name,'...
                               'sourceFile,'...
                               'importTimestamp/1.0 as importTimestamp '...
                               'FROM barometer LIMIT 1']);
    if isempty(barometer)
        return
    end
    RSK.barometer = barometer;
    barometerData = doSelect(RSK, ['SELECT timestamp/1.0 as tstamp_ms,'...
                                   'pressure/1.0 as pressure '...
                                   'FROM barometerData ORDER BY id']);
    if ~isempty(barometerData)
        RSK.barometerData = struct('tstamp_ms', [barometerData.tstamp_ms]', ...
                                   'pressure', [barometerData.pressure]');
    end
end

%% Nested function reading channelGroup family tables (schema 3.2.0+)
function RSK = readchannelgrouptables(RSK)
    % Schedule/channel-group linkage tables (RSKTOOLS-465). Absent on v2
    % and EPdesktop files - fall back to empty rather than failing.
    RSK.channelGroups = [];
    RSK.channelGroupChannels = [];
    RSK.scheduleChannelGroups = [];
    tables = doSelect(RSK, ['SELECT name FROM sqlite_master WHERE type="table" '...
                            'AND name IN ("channelGroup","channelGroupChannel","scheduleChannelGroup")']);
    if isempty(tables)
        return
    end
    if any(strcmp({tables.name}, 'channelGroup'))
        RSK.channelGroups = doSelect(RSK, 'SELECT id, label FROM channelGroup ORDER BY id');
    end
    if any(strcmp({tables.name}, 'channelGroupChannel'))
        RSK.channelGroupChannels = doSelect(RSK, ['SELECT id,'...
                                                  'channelGroupId,'...
                                                  'instrumentChannelId '...
                                                  'FROM channelGroupChannel ORDER BY id']);
    end
    if any(strcmp({tables.name}, 'scheduleChannelGroup'))
        RSK.scheduleChannelGroups = doSelect(RSK, ['SELECT id,'...
                                                   'scheduleId,'...
                                                   'channelGroupId '...
                                                   'FROM scheduleChannelGroup ORDER BY id']);
    end
end

%% Nested function reading power table
function RSK = readpowertable(RSK)
    if ~isempty(doSelect(RSK, 'SELECT name FROM sqlite_master WHERE type="table" AND name="power"')) && ...
       ~isempty(RSK.instruments) && isfield(RSK.instruments, 'firmwareType') && RSK.instruments.firmwareType > 103;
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
