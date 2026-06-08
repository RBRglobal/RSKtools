function tf = channelallnan(RSK, channel)

% channelallnan - Test whether a channel is all-NaN (or absent) everywhere.
%
% Syntax:  tf = channelallnan(RSK, channel)
%
% Returns true if and only if the named channel contains no non-NaN value
% in ANY schedule (and any cast/profile element within a schedule). A
% channel that is absent from the file, or absent from a particular
% schedule's data matrix, is treated as all-NaN for that schedule. Returns
% false as soon as a single non-NaN value is found anywhere.
%
% This mirrors the pyRSKtools RSK.channelallnan helper. It is used by the
% dependency guards (e.g. getseapressure, requiresalinity) to distinguish
% "channel present and populated" from "channel present but entirely NaN" -
% the latter being a data problem rather than a missing channel.
%
% Note on data layout: RSK.dataArrays{scheduleId} is an array of structs
% (one element per cast/profile after RSKreadprofiles, or a single element
% after RSKreaddata); each element carries its own .values matrix whose
% columns follow the global RSK.channels order. A schedule (or element) may
% have fewer columns than numel(RSK.channels) when a derived channel has
% not yet been written (see appendnanchannel), so the column index is
% bounds-checked per element.
%
% Inputs:
%    RSK     - Structure containing the logger metadata and data.
%
%    channel - Channel longName (char) as written in RSK.channels.
%
% Outputs:
%    tf - Logical scalar. true if the channel is all-NaN/absent across all
%         schedules, false if any schedule has a non-NaN value.
%
% See also: getchannelindex, getseapressure, requiresalinity.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-05-29

% If the channel is not in the global channel list at all, it is absent
% everywhere -> all-NaN by definition.
if ~ismember(lower(channel), lower({RSK.channels.longName}))
    tf = true;
    return
end

col = getchannelindex(RSK, channel);

for scheduleId = 1:RSK.scheduleNumber
    dataset = RSK.dataArrays{scheduleId};
    if isempty(dataset) || ~isfield(dataset, 'values')
        continue % nothing to inspect for this schedule
    end

    for ndx = 1:numel(dataset)
        values = dataset(ndx).values;
        % Skip elements where the channel column has not been written yet.
        if size(values, 2) < col
            continue
        end
        if ~all(isnan(values(:, col)))
            tf = false; % found a non-NaN value -> not all-NaN
            return
        end
    end
end

tf = true;

end
