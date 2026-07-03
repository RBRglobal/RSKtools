function filled_datasets = filldataset(RSK, schedule_list, channels, dataref)
    % filldataset - Fill NaN values using nearest-earlier reference data.
    %
    % For each schedule, replaces NaN values in the specified channels with
    % the most recent non-NaN value from the reference dataset (by timestamp).
    %
    % Performance: O(n) forward-fill + O(m log n) binary search per cast.
    % Fully vectorized — no row-level loops.
    %
    % Inputs:
    %    RSK           - Structure with RSK.dataArrays cell array.
    %    schedule_list - Vector of schedule IDs to process.
    %    channels      - Vector of column indices in "values" to fill.
    %    dataref       - Reference struct with .tstamp and .values fields,
    %                    sorted by timestamp (from getrefdataset).
    %
    % Outputs:
    %    filled_datasets - Cell array of filled dataset structs.

    filled_datasets = cell(numel(schedule_list), 1);

    if isempty(dataref.tstamp)
        for s = 1:numel(schedule_list)
            filled_datasets{s} = RSK.dataArrays{schedule_list(s)};
        end
        return
    end

    %--- Step 1: Forward-fill reference data (O(n), one-time) ---
    % After this, dataref_filled(i,j) holds the most recent non-NaN value
    % at or before row i for column j. This replaces the inner while-loop
    % that walked backwards past NaN values.
    dataref_filled = fillmissing(dataref.values, 'previous');

    %--- Step 1b: Deduplicate reference timestamps ---
    % getrefdataset sorts but does not deduplicate. Two schedules could
    % sample at the same millisecond, producing duplicate timestamps.
    % interp1 requires unique x values — duplicates cause undefined behaviour.
    % Keep the LAST occurrence (matches original find(..., 'last') semantics).
    [ref_tstamp, ia] = unique(dataref.tstamp, 'last');
    ia = sort(ia);                       % unique('last') does not guarantee sorted output
    ref_tstamp = dataref.tstamp(ia);     % sorted, unique timestamps
    ref_idx_vec = ia;                    % maps interp1 output -> row in dataref_filled

    %--- Step 2: Process each schedule ---
    for s = 1:numel(schedule_list)
        schedule = schedule_list(s);
        dataset = RSK.dataArrays{schedule};

        if ~isfield(dataset, 'tstamp') || ~isfield(dataset, 'values')
            if RSK.scheduleNumber > 1 && isfield(RSK.schedules, 'label') ...
                    && ~isempty(RSK.schedules(schedule).label)
                warning('Schedule %s is missing required fields. Skipping.', RSK.schedules(schedule).label);
            else
                warning('A schedule is missing required fields. Skipping.');
            end
            continue
        end

        castidx = getdataindex(RSK, 'scheduleId', schedule);
        filled_dataset = dataset;

        for ndx = castidx
            values = dataset(ndx).values(:, channels);

            % Early exit if no NaN at all in this cast
            if ~any(isnan(values), 'all')
                continue
            end

            %--- Step 2a: Binary search timestamps (O(m log n), once per cast) ---
            % Maps each cast timestamp to the row index of the nearest-earlier
            % reference timestamp. One call handles ALL channels.
            tstamp = dataset(ndx).tstamp;
            ref_indices = interp1(ref_tstamp, ref_idx_vec, tstamp, 'previous', NaN);
            ref_indices = round(ref_indices);

            %--- Step 2b: Vectorized fill per channel (O(m) per channel) ---
            for j = 1:size(values, 2)
                nan_mask = isnan(values(:, j));
                if ~any(nan_mask), continue; end

                % Rows that are NaN AND have a valid reference index
                fillable = nan_mask & ~isnan(ref_indices);
                if ~any(fillable), continue; end

                % Index into forward-filled reference — direct array lookup
                fill_vals = dataref_filled(ref_indices(fillable), j);

                % Guard: leading NaN in reference that forward-fill couldn't resolve
                has_data = ~isnan(fill_vals);
                fill_rows = find(fillable);
                values(fill_rows(has_data), j) = fill_vals(has_data);
            end

            filled_dataset(ndx).values(:, channels) = values;
        end

        filled_datasets{s} = filled_dataset;
    end
end
