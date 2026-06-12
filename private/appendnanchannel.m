function RSK = appendnanchannel(RSK, schedule_list, col)
    % appendnanchannel - Add a NaN column for specified schedules if the scheduleId is not in schedule_list.
    %
    % Syntax:  
    %    RSK = appendnanchannel(RSK, schedule_list, col)
    %
    % Inputs:
    %    RSK           - Structure containing dataset attributes like RSK.data, RSK.data2, etc.
    %    schedule_list - A vector of scheduleIds to check.
    %    col           - The column index to be set to NaN.
    %
    % Outputs:
    %    RSK           - The updated RSK structure with the NaN column added where necessary.
    
    for scheduleId = 1:RSK.scheduleNumber
        % If scheduleId is not in schedule_list
        if ~ismember(scheduleId, schedule_list)
            % Determine which dataset to modify
            dataset = RSK.dataArrays{scheduleId};
            
            % Check if the column already exists
            for i = 1:length(dataset)
                if size(dataset(i).values, 2) < col  % Check if the column index is out of bounds
                    % Add the column with NaNs for the entire dataset in place
                    dataset(i).values(:, col) = NaN * ones(size(dataset(i).values, 1), 1);
                end
            end

            % Assign the updated dataset back to the RSK structure
            RSK.dataArrays{scheduleId} = dataset;
        end
    end
end
