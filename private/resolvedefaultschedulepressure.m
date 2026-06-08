function id = resolvedefaultschedulepressure(RSK)
    % resolvedefaultschedulepressure - Resolve the profile-detection default
    % schedule selector by finding the schedule with the most usable
    % Pressure samples, then Sea Pressure, then the generic default
    % schedule heuristic.
    %
    % Syntax: id = resolvedefaultschedulepressure(RSK)

    if RSK.scheduleNumber == 1
        id = 1;
        return
    end

    id = resolvebychannel(RSK, 'Pressure');
    if ~isempty(id)
        return
    end

    id = resolvebychannel(RSK, 'Sea Pressure');
    if ~isempty(id)
        return
    end

    id = resolvedefaultschedule(RSK);
end

function id = resolvebychannel(RSK, channelName)
    id = [];

    try
        channelCol = getchannelindex(RSK, channelName);
    catch
        return
    end

    bestCount = 0;
    bestId = 1;
    for scheduleId = 1:RSK.scheduleNumber
        dataset = RSK.dataArrays{scheduleId};
        count = 0;
        for ndx = 1:length(dataset)
            if size(dataset(ndx).values, 2) >= channelCol
                count = count + sum(~isnan(dataset(ndx).values(:, channelCol)));
            end
        end
        if count > bestCount
            bestCount = count;
            bestId = scheduleId;
        end
    end

    if bestCount > 0
        id = bestId;
    end
end
