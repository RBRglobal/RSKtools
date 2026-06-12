function schedules_list = getscheduleslist(RSK, schedules)
    % getscheduleslist - Resolve schedule input to a list of schedule IDs.
    %
    % Accepts:
    %   - 'all'           -> all schedule IDs
    %   - 'default'       -> reserved generic default selector (not a
    %                        literal label): most non-NaN Conductivity
    %                        samples, then Temperature, then schedule 1
    %   - 'label_string'  -> ID of that label
    %   - {'label1','label2'} -> IDs of those labels
    %   - integer or vector of integers (legacy, internal passthrough)
    %   - -1 (legacy for 'all')

    if nargin < 2 || (isnumeric(schedules) && all(schedules == -1))
        schedules_list = 1:RSK.scheduleNumber;
    elseif isnumeric(schedules)
        schedules_list = schedules(:)';
    else
        schedules_list = resolveschedules(RSK, schedules);
    end
end
