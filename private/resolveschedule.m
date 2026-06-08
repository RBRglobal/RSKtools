function id = resolveschedule(RSK, schedule)
    % resolveschedule - Resolve a single schedule specification to one integer ID.
    %
    % Syntax: id = resolveschedule(RSK, schedule)
    %
    % Inputs:
    %    RSK      - Structure with RSK.schedules.
    %    schedule - 'default' or a label string. Here 'default' is a reserved
    %               selector, not a literal label: it resolves via
    %               resolvedefaultschedule. (An integer is also accepted for
    %               internal passthrough; it is not part of the public API.)
    %
    % Outputs:
    %    id - Scalar integer schedule ID.

    if isnumeric(schedule)
        id = schedule;
        return
    end

    if ischar(schedule)
        if strcmpi(schedule, 'default')
            id = resolvedefaultschedule(RSK);
        else
            id = labeltoid(RSK, schedule);
        end
    else
        error('RSKtools:invalidScheduleInput', ...
            'schedule must be ''default'' or a label string.');
    end
end
