function scheduleCell = resolveplotschedules(RSK, schedules, nChannels)
    % resolveplotschedules - Normalize plotting schedule input to one schedule list per channel.
    %
    % Syntax:
    %    scheduleCell = resolveplotschedules(RSK, schedules, nChannels)
    %
    % Inputs:
    %    RSK       - Structure containing schedule metadata.
    %    schedules - Plot schedule selector. Supports:
    %                * numeric scalar/vector
    %                * label string, 'default', or 'all'
    %                * flat cell array of labels / IDs to apply to all channels
    %                * per-channel cell array where each element is a schedule
    %                  selector or nested cell array of schedule selectors
    %                Here 'default' is a reserved selector, not a literal
    %                label: it resolves via resolvedefaultschedule.
    %    nChannels - Number of plotted channels.
    %
    % Outputs:
    %    scheduleCell - 1xnChannels cell array of integer schedule ID vectors.

    if nargin < 3 || isempty(nChannels)
        nChannels = 1;
    end

    if isnumeric(schedules) || ischar(schedules)
        ids = resolvescheduleset(RSK, schedules);
        scheduleCell = repmat({ids}, 1, nChannels);
        return
    end

    if ~iscell(schedules) || isempty(schedules)
        error('RSKtools:invalidScheduleInput', ...
            'schedules must be a label string or a cell array of schedule selectors.');
    end

    hasNestedCells = any(cellfun(@iscell, schedules));
    isFlatLabelSet = all(cellfun(@ischar, schedules));

    if hasNestedCells && numel(schedules) == 1
        ids = resolvescheduleset(RSK, schedules{1});
        scheduleCell = repmat({ids}, 1, nChannels);
        return
    end

    if hasNestedCells || (~isFlatLabelSet && numel(schedules) == nChannels)
        if numel(schedules) ~= nChannels
            error('RSKtools:invalidScheduleInput', ...
                'Per-channel schedules input must contain one entry for each requested channel.');
        end

        scheduleCell = cell(1, nChannels);
        for i = 1:nChannels
            scheduleCell{i} = resolvescheduleset(RSK, schedules{i});
        end
        return
    end

    ids = resolvescheduleset(RSK, schedules);
    scheduleCell = repmat({ids}, 1, nChannels);
end

function ids = resolvescheduleset(RSK, selector)
    if isnumeric(selector) || ischar(selector)
        ids = resolveschedules(RSK, selector);
        return
    end

    if ~iscell(selector) || isempty(selector)
        error('RSKtools:invalidScheduleInput', ...
            'Each schedule selector must be numeric, a label string, or a cell array of selectors.');
    end

    ids = [];
    for i = 1:numel(selector)
        ids = [ids resolvescheduleset(RSK, selector{i})]; %#ok<AGROW>
    end
    ids = unique(ids, 'stable');
end
