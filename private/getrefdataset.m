function result = getrefdataset(RSK, channels, schedules, combined)
    % Generate a memory-efficient reference dataset by concatenating specified channels.
    %
    % Parameters:
    %    RSK: Object containing dataset attributes like RSK.data, RSK.data2, etc.
    %    channels: Vector of indices specifying which columns in "values" to include.
    %    schedules: Vector of integers representing schedules (1 for RSK.data, 2 for RSK.data2, etc.).
    %    combined: Logical flag indicating if the dataset is to be combined (for plotting, for example). Default is false.
    %
    % Returns:
    %    result: A concatenated struct array sorted by the 'tstamp' field.

    if nargin < 3 || isempty(schedules)
        schedules = -1;
    end
    if nargin < 4
        combined = false;
    end

    % Default to all schedules if schedules = -1
    if isequal(schedules, -1)
        schedules = 1:RSK.scheduleNumber;
    end

    % Initialize the result with empty fields
    result.tstamp = [];
    result.scheduleId = [];
    result.values = [];

    % Process each schedule individually
    for idx = schedules
        % Fetch the dataset for this schedule
        dataset = RSK.dataArrays{idx};

        % Ensure required fields exist
        if ~isfield(dataset, 'tstamp') || ~isfield(dataset, 'scheduleId') || ~isfield(dataset, 'values')
            if RSK.scheduleNumber > 1 && isfield(RSK.schedules, 'label') ...
                    && ~isempty(RSK.schedules(idx).label)
                warning('Schedule %s missing required fields. Skipping.', RSK.schedules(idx).label);
            else
                warning('A schedule is missing required fields. Skipping.');
            end
            continue;
        end

        castidx = getdataindex(RSK,'scheduleId',idx);
        for ndx = castidx
            % Extract necessary fields
            tstamp = dataset(ndx).tstamp;
            scheduleId = dataset(ndx).scheduleId;
            values = dataset(ndx).values(:, channels); % Retain only specified channels

            % Apply filtering for non-NaN values if not combined
            if ~combined
                valid_rows = ~all(isnan(values), 2);
                tstamp = tstamp(valid_rows);
                scheduleId = scheduleId(valid_rows);
                values = values(valid_rows, :);
            end

            % Append to the result incrementally
            result.tstamp = [result.tstamp; tstamp];
            result.scheduleId = [result.scheduleId; scheduleId];
            result.values = [result.values; values];
        end
    end

    % Sort the concatenated result by timestamp
    if ~isempty(result.tstamp)
        [~, sort_idx] = sort(result.tstamp);
        result.tstamp = result.tstamp(sort_idx);
        result.scheduleId = result.scheduleId(sort_idx);
        result.values = result.values(sort_idx, :);
    end
end
