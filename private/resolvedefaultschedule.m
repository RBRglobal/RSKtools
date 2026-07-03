function id = resolvedefaultschedule(RSK)
    % resolvedefaultschedule - Resolve the reserved generic default schedule
    % selector by finding the schedule with the most non-NaN Conductivity
    % samples, then Temperature data, then falling back to schedule 1.
    %
    % Syntax: id = resolvedefaultschedule(RSK)

    if RSK.scheduleNumber == 1
        id = 1;
        return
    end

    % Try Conductivity first
    try
        Ccol = getchannelindex(RSK, 'Conductivity');
        bestCount = 0;
        bestId = 1;
        for i = 1:RSK.scheduleNumber
            dataset = RSK.dataArrays{i};
            count = 0;
            for ndx = 1:length(dataset)
                % Ccol is a global-union channel index; a schedule's values matrix
                % may be narrower (it only holds its own channels), so bounds-check.
                if size(dataset(ndx).values, 2) >= Ccol
                    count = count + sum(~isnan(dataset(ndx).values(:, Ccol)));
                end
            end
            if count > bestCount
                bestCount = count;
                bestId = i;
            end
        end
        if bestCount > 0
            id = bestId;
            RSKwarning('Default schedule resolved%s (most Conductivity data).', scheduletag(RSK, id, 'to'));
            return
        end
    catch
        % No Conductivity channel
    end

    % Try Temperature
    try
        Tcol = getchannelindex(RSK, 'Temperature');
        bestCount = 0;
        bestId = 1;
        for i = 1:RSK.scheduleNumber
            dataset = RSK.dataArrays{i};
            count = 0;
            for ndx = 1:length(dataset)
                if size(dataset(ndx).values, 2) >= Tcol
                    count = count + sum(~isnan(dataset(ndx).values(:, Tcol)));
                end
            end
            if count > bestCount
                bestCount = count;
                bestId = i;
            end
        end
        if bestCount > 0
            id = bestId;
            RSKwarning('Default schedule resolved%s (most Temperature data).', scheduletag(RSK, id, 'to'));
            return
        end
    catch
        % No Temperature channel
    end

    % Fallback
    RSKwarning('No Conductivity or Temperature data found to auto-detect the default schedule. Falling back to the first schedule.');
    id = 1;
end
