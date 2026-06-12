function id = resolvedefaultschedulect(RSK)
    % resolvedefaultschedulect - Resolve the CT-specific default schedule
    % selector by finding the schedule with the most non-NaN Conductivity
    % data that also has Temperature. Raises error if none found.
    %
    % Syntax: id = resolvedefaultschedulect(RSK)

    if RSK.scheduleNumber == 1
        id = 1;
        return
    end

    try
        Ccol = getchannelindex(RSK, 'Conductivity');
        Tcol = getchannelindex(RSK, 'Temperature');
    catch
        error('RSKtools:noCTSchedule', ...
            'No schedule has both Conductivity and Temperature channels.');
    end

    bestCount = 0;
    bestId = -1;
    for i = 1:RSK.scheduleNumber
        dataset = RSK.dataArrays{i};
        cCount = 0;
        tCount = 0;
        for ndx = 1:length(dataset)
            % Ccol/Tcol are global-union indices; a schedule's values matrix may be
            % narrower (it only holds its own channels), so bounds-check each access.
            ncol = size(dataset(ndx).values, 2);
            if ncol >= Ccol
                cCount = cCount + sum(~isnan(dataset(ndx).values(:, Ccol)));
            end
            if ncol >= Tcol
                tCount = tCount + sum(~isnan(dataset(ndx).values(:, Tcol)));
            end
        end
        if cCount > 0 && tCount > 0 && cCount > bestCount
            bestCount = cCount;
            bestId = i;
        end
    end

    if bestId == -1
        error('RSKtools:noCTSchedule', ...
            'No schedule has both Conductivity and Temperature data.');
    end

    id = bestId;
end
