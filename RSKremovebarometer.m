function RSK = RSKremovebarometer(RSK)

% RSKremovebarometer - Remove an imported barometer and its artefacts.
%
% Syntax:  [RSK] = RSKremovebarometer(RSK)
%
% Detaches the barometer attached by RSKimportbarometer (and the pres002
% atmospheric-pressure channel and schedule it added), then re-derives sea
% pressure with the default constant atmospheric pressure (10.1325 dbar). Depth
% is re-derived too, but only if a Depth channel already exists, using
% RSKderivedepth defaults (latitude 45, TEOS-10); if you derived depth with
% non-default parameters, re-run RSKderivedepth afterwards.
%
% Acts in memory only; persist the result with RSK2RSKFULL or RSK2RSK. If no
% barometer is attached this is a no-op. To apply a different barometer, call
% this first, then RSKimportbarometer again.
%
% Inputs:
%    [Required] - RSK - Structure with an imported barometer attached.
%
% Outputs:
%    RSK - Structure with the barometer artefacts removed and sea pressure
%          (and any pre-existing depth) re-derived with the constant
%          atmospheric pressure.
%
% Example:
%    rsk = RSKimportbarometer(rsk, 'barometer.csv');
%    rsk = RSKderiveseapressure(rsk);
%    rsk = RSKremovebarometer(rsk);   % back to the constant atmosphere
%
% See also: RSKimportbarometer, RSKderiveseapressure, RSKderivedepth.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-11

if ~isfield(RSK, 'barometer') || isempty(RSK.barometer)
    RSK = RSKappendtolog(RSK, 'RSKremovebarometer: no barometer attached, nothing to do');
    return
end

% Depth is not a barometer artefact (it survives the teardown): capture its
% presence up front so the re-derive below cannot introduce a channel that
% was never there.
hadDepth = any(strcmpi({RSK.channels.longName}, 'Depth'));

% --- Remove the sch_patm schedule, its continuous row and its dataArray ---
schPatmIdx = [];
if isfield(RSK, 'schedules') && ~isempty(RSK.schedules) && isfield(RSK.schedules, 'label')
    schPatmIdx = find(strcmp({RSK.schedules.label}, 'sch_patm'), 1);
end
if ~isempty(schPatmIdx)
    schPatmId = RSK.schedules(schPatmIdx).scheduleID;
    RSK.dataArrays(schPatmIdx) = [];
    RSK.schedules(schPatmIdx) = [];
    if isfield(RSK, 'continuous') && ~isempty(RSK.continuous)
        RSK.continuous([RSK.continuous.scheduleId] == schPatmId) = [];
    end
    RSK.scheduleNumber = numel(RSK.schedules);
end

% --- Remove the pres002 column from every remaining dataArray ---
% Data columns are positional with RSK.channels (getchannelindex /
% RSKaddchannel / addchannelmetadata all map channel -> column by the index
% into RSK.channels), so capture the column index before the channel row is
% removed; dropping the channel row and the same values column keeps every
% later channel/column pair in sync.
pres002Mask = strcmp({RSK.channels.shortName}, 'pres002');
for c = sort(find(pres002Mask), 'descend')
    for i = 1:numel(RSK.dataArrays)
        da = RSK.dataArrays{i};
        if isempty(da)
            continue
        end
        for e = 1:numel(da)
            if size(da(e).values, 2) >= c
                da(e).values(:, c) = [];
            end
        end
        RSK.dataArrays{i} = da;
    end
end

% --- Remove the pres002 channel row(s), collecting channelIDs first ---
pres002Ids = [RSK.channels(pres002Mask).channelID];
RSK.channels(pres002Mask) = [];

% --- Remove the matching instrumentChannels rows ---
if ~isempty(pres002Ids)
    if isfield(RSK, 'instrumentChannels') && ~isempty(RSK.instrumentChannels)
        RSK.instrumentChannels(ismember([RSK.instrumentChannels.channelID], pres002Ids)) = [];
    end
    % Keep the unfiltered copy (used by RSKreaddata column mapping) in sync.
    if isfield(RSK, 'instrumentChannels_unfiltered') && ~isempty(RSK.instrumentChannels_unfiltered)
        RSK.instrumentChannels_unfiltered(ismember([RSK.instrumentChannels_unfiltered.channelID], pres002Ids)) = [];
    end
end

% --- Remove the gr_patm channelGroup and its linkage rows ---
grPatmIds = [];
if isfield(RSK, 'channelGroups') && ~isempty(RSK.channelGroups)
    grMask = strcmp({RSK.channelGroups.label}, 'gr_patm');
    grPatmIds = [RSK.channelGroups(grMask).id];
    RSK.channelGroups(grMask) = [];
end
if ~isempty(grPatmIds)
    if isfield(RSK, 'channelGroupChannels') && ~isempty(RSK.channelGroupChannels)
        RSK.channelGroupChannels(ismember([RSK.channelGroupChannels.channelGroupId], grPatmIds)) = [];
    end
    if isfield(RSK, 'scheduleChannelGroups') && ~isempty(RSK.scheduleChannelGroups)
        RSK.scheduleChannelGroups(ismember([RSK.scheduleChannelGroups.channelGroupId], grPatmIds)) = [];
    end
end

RSK.barometer = [];
RSK.barometerData = [];

% --- Re-derive sea pressure (and pre-existing depth) with the legacy constant ---
if haspressuredata(RSK)
    RSK = RSKderiveseapressure(RSK);
    if hadDepth
        RSK = RSKderivedepth(RSK);
        RSK = RSKappendtolog(RSK, ['Imported barometer removed; sea pressure and ' ...
            'depth re-derived with constant atmospheric pressure']);
    else
        RSK = RSKappendtolog(RSK, ['Imported barometer removed; sea pressure ' ...
            're-derived with constant atmospheric pressure']);
    end
else
    % Teardown only: no loaded data (or no pressure channel) to re-derive from.
    RSK = RSKappendtolog(RSK, 'Imported barometer removed');
end

% Sync RSK.data snapshot at exit (Option D).
if isfield(RSK, 'dataArrays') && ~isempty(RSK.dataArrays)
    RSK.data = RSK.dataArrays{1};
end

end


%% ========================================================================
function tf = haspressuredata(RSK)
    % True when data is loaded and a pressure channel (Pressure or BPR
    % pressure) is present -- the inputs RSKderiveseapressure re-derives from.
    tf = false;
    if ~isfield(RSK, 'dataArrays') || isempty(RSK.dataArrays) || isempty(RSK.dataArrays{1})
        return
    end
    da = RSK.dataArrays{1};
    if ~isfield(da, 'tstamp') || isempty(cat(1, da(:).tstamp))
        return
    end
    tf = any(strcmpi({RSK.channels.longName}, 'Pressure')) || ...
         any(strcmpi({RSK.channels.longName}, 'BPR pressure'));
end
