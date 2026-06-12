function RSK = readchannels(RSK)

%READCHANNELS - Populate the channels table (pre-3.0.0 schema).
%
% Syntax:  [RSK] = READCHANNELS(RSK)
%
% If available, uses the instrumentChannels table to read the channels with
% matching channelID, ordered by channelOrder. The channelOrder field is
% stored on each channel for use by RSK2RSKFULL when mapping channels to
% data table columns. When instrumentChannels is not available, falls back
% to reading directly from the channels table with channelID as the order.
% Removes non-marine channels (unless EPdesktop) and enumerates duplicates.
%
% Inputs:
%    RSK - Structure opened using RSKopen.m.
%
% Outputs:
%    RSK - Structure containing channels with channelOrder field.
%
% See also: readstandardtables, RSKopen.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-04-09

p = inputParser;
addRequired(p, 'RSK', @isstruct);
parse(p, RSK)

RSK = p.Results.RSK;

tables = doSelect(RSK, 'SELECT name FROM sqlite_master WHERE type="table"');

if any(strcmpi({tables.name}, 'instrumentChannels')) 
    RSK.instrumentChannels = doSelect(RSK, 'select * from instrumentChannels');
    columns = doSelect(RSK, 'PRAGMA table_info(channels)');
    if any(strcmp({columns.name},'unitsPlainText'))
        RSK.channels = doSelect(RSK, ['SELECT c.shortName as shortName,'...
                            'c.longName as longName,'...
                            'c.units as units, '...
                            'c.unitsPlainText as unitsPlainText,'...
                            'c.channelID as channelID,'...
                            'ic.channelOrder as channelOrder '...
                            'FROM instrumentChannels ic '...
                            'JOIN channels c ON ic.channelID = c.channelID '...
                            'ORDER by ic.channelOrder']);
    else
        RSK.channels = doSelect(RSK, ['SELECT c.shortName as shortName,'...
                            'c.longName as longName,'...
                            'c.units as units, '...
                            'c.channelID as channelID,'...
                            'ic.channelOrder as channelOrder '...
                            'FROM instrumentChannels ic '...
                            'JOIN channels c ON ic.channelID = c.channelID '...
                            'ORDER by ic.channelOrder']);
    end
end


if (~isfield(RSK,'channels')||isempty(RSK.channels))
    % check if unitsPlainText exists in channels
    columns = doSelect(RSK, 'PRAGMA table_info(channels)');
    if any(strcmp({columns.name},'unitsPlainText'))
        RSK.channels = doSelect(RSK,'SELECT shortName, longName, units, unitsPlainText, channelID, channelID as channelOrder FROM channels ORDER by channels.channelID');
    else
        RSK.channels = doSelect(RSK,'SELECT shortName, longName, units, channelID, channelID as channelOrder FROM channels ORDER by channels.channelID');
    end
end

% ensure there is no trailing space at the end of the longName
% workaround Ruskin bug RSK-8255
for k=1:length(RSK.channels)
    if (RSK.channels(k).longName(end)==' ')
        RSK.channels(k).longName=RSK.channels(k).longName(1:end-1);
    end
end

RSK = removenonmarinechannels(RSK);
RSK = renamechannels(RSK);

end