function RSK = renamechannels(RSK)

%RENAMECHANNELS - Renames channels that require a more descriptive
% name and enumerates duplicate channel long names.
%
% Syntax: [RSK] = RENAMECHANNELS(RSK)
%
% Preserves the original DB longName in a dbLongName field (used by
% RSK2RSKFULL to write back the unmodified name). Then renames channels
% by shortName to more descriptive longNames:
%
%   Pressure Gauge Temperature:     temp05, temp10, temp28, temp29, temp60
%   Conductivity Cell Temperature:  temp11, temp22, temp34, temp54
%   External Cabled Temperature:    temp13
%   Optode Temperature:             temp16, temp24
%   Irradiance Temperature:         temp30
%   Rinko Temperature:              temp01
%   Mets Temperature:               temp06
%   AADI Temperature:               temp07
%   Quadrante Temperature:          temp62
%   Tridente Temperature:           temp39
%   Dissolved O2:                   doxy*, ddox*
%   Sea Pressure:                   pres08
%
% After renaming, enumerates duplicate longNames (2nd gets '2', etc.).
%
% Inputs:
%    RSK - Structure containing metadata.
%
% Outputs:
%    RSK - Structure with modified channel long names.
%
% See also: RSKopen.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-04-09

% Preserve original DB longNames before any renaming.
% RSK2RSKFULL uses dbLongName to write the unmodified name back to the DB.
for k = 1:length(RSK.channels)
    if ~isfield(RSK.channels, 'dbLongName') || isempty(RSK.channels(k).dbLongName)
        RSK.channels(k).dbLongName = RSK.channels(k).longName;
    end
end

shortName = {RSK.channels.shortName};

% Pressure Gauge Temperature group
idx = (strcmpi(shortName, 'temp05') | strcmpi(shortName, 'temp10') | ...
       strcmpi(shortName, 'temp28') | strcmpi(shortName, 'temp29') | ...
       strcmpi(shortName, 'temp60'));
if any(idx)
    [RSK.channels(idx).longName] = deal('Pressure Gauge Temperature');
end

% Conductivity Cell Temperature group
idx = (strcmpi(shortName, 'temp11') | strcmpi(shortName, 'temp22') | ...
       strcmpi(shortName, 'temp34') | strcmpi(shortName, 'temp54'));
if any(idx)
    [RSK.channels(idx).longName] = deal('Conductivity Cell Temperature');
end

% External Cabled Temperature
idx = strcmpi(shortName, 'temp13');
if any(idx)
    [RSK.channels(idx).longName] = deal('External Cabled Temperature');
end

% Optode Temperature group
idx = (strcmpi(shortName, 'temp16') | strcmpi(shortName, 'temp24'));
if any(idx)
    [RSK.channels(idx).longName] = deal('Optode Temperature');
end

% Sensor-specific temperature renames
idx = strcmpi(shortName, 'temp30');
if any(idx)
    [RSK.channels(idx).longName] = deal('Irradiance Temperature');
end

idx = strcmpi(shortName, 'temp01');
if any(idx)
    [RSK.channels(idx).longName] = deal('Rinko Temperature');
end

idx = strcmpi(shortName, 'temp06');
if any(idx)
    [RSK.channels(idx).longName] = deal('Mets Temperature');
end

idx = strcmpi(shortName, 'temp07');
if any(idx)
    [RSK.channels(idx).longName] = deal('AADI Temperature');
end

idx = strcmpi(shortName, 'temp62');
if any(idx)
    [RSK.channels(idx).longName] = deal('Quadrante Temperature');
end

idx = strcmpi(shortName, 'temp39');
if any(idx)
    [RSK.channels(idx).longName] = deal('Tridente Temperature');
end

% Dissolved O2
idx = strncmpi(shortName, 'doxy', 4) | strncmpi(shortName, 'ddox', 4);
if any(idx)
    [RSK.channels(idx).longName] = deal('Dissolved O2');
end

% Sea Pressure
idx = strcmpi(shortName, 'pres08');
if any(idx)
    [RSK.channels(idx).longName] = deal('Sea Pressure');
end



% Enumerate duplicate longnames.
longname = {RSK.channels.longName};
[~, ~, channameidx] = unique(longname, 'stable');
idx = find(hist(channameidx, unique(channameidx))>1);

for ndup = 1:length(idx)
    duplicates = find(channameidx == idx(ndup));
    for k = 2:length(duplicates) % Start from the second duplicate
        ndx = duplicates(k);
        RSK.channels(ndx).longName = [RSK.channels(ndx).longName '' num2str(k)];
    end
end

end