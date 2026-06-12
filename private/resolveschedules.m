function ids = resolveschedules(RSK, schedules)
    % resolveschedules - Resolve schedule specification to vector of integer IDs.
    %
    % Syntax: ids = resolveschedules(RSK, schedules)
    %
    % Inputs:
    %    RSK       - Structure with RSK.schedules and RSK.scheduleNumber.
    %    schedules - 'all', 'default', a label string, or a cell array of
    %                label strings. Here 'default' is a reserved selector,
    %                not a literal label: it resolves via
    %                resolvedefaultschedule. (Numeric IDs are also accepted
    %                for internal passthrough between functions; they are not
    %                part of the public, documented API.)
    %
    % Outputs:
    %    ids - Row vector of integer schedule IDs.

    if isnumeric(schedules)
        % Internal int passthrough
        ids = schedules(:)';
        return
    end

    if ischar(schedules)
        if strcmpi(schedules, 'all')
            ids = 1:RSK.scheduleNumber;
        elseif strcmpi(schedules, 'default')
            ids = resolvedefaultschedule(RSK);
        else
            ids = labeltoid(RSK, schedules);
        end
    elseif iscell(schedules)
        ids = [];
        for i = 1:numel(schedules)
            selector = schedules{i};
            if isnumeric(selector)
                ids = [ids selector(:)']; %#ok<AGROW>
            elseif ischar(selector)
                if strcmpi(selector, 'all')
                    ids = [ids 1:RSK.scheduleNumber]; %#ok<AGROW>
                else
                    ids = [ids resolveschedule(RSK, selector)]; %#ok<AGROW>
                end
            else
                error('RSKtools:invalidScheduleInput', ...
                    'Each cell element must be a label string.');
            end
        end
        ids = unique(ids, 'stable');
    else
        error('RSKtools:invalidScheduleInput', ...
            'schedules must be ''all'', ''default'', a label string, or a cell array of label strings.');
    end
end
