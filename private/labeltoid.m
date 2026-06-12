function id = labeltoid(RSK, label)
    % labeltoid - Map a schedule label string to its schedule ID.
    %
    % Syntax: id = labeltoid(RSK, label)
    %
    % Inputs:
    %    RSK   - Structure containing RSK.schedules with label field.
    %    label - String label to find (e.g., 'CTD', 's.CTD').
    %
    % Outputs:
    %    id - Integer schedule ID.

    for i = 1:length(RSK.schedules)
        if strcmp(RSK.schedules(i).label, label)
            id = i;
            return
        end
    end

    error('RSKtools:invalidScheduleLabel', ...
        'Schedule label ''%s'' not found. Use RSK.schedules to check available schedule labels.', label);
end
