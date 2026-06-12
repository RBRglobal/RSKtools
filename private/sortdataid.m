function RSK = sortdataid(RSK)
    % Initialize the starting ID
    currentId = 1;
    
    % Process each schedule based on scheduleNumber
    for scheduleNum = 1:RSK.scheduleNumber
        % Get the current data from dataArrays
        scheduleData = RSK.dataArrays{scheduleNum};

        % Get number of entries in the current schedule
        numDataEntries = length(scheduleData);

        % Reset sampleIndex for each schedule
        sampleIndex = 1;

        % Process each data entry in the current schedule
        for dataIdx = 1:numDataEntries
            % Get number of values in this data entry
            numValues = length(RSK.dataArrays{scheduleNum}(dataIdx).tstamp);

            % Create arrays of sequential numbers for scheduleId, datasetId, id and sampleIndex
            RSK.dataArrays{scheduleNum}(dataIdx).id = (currentId:(currentId + numValues - 1))';
            RSK.dataArrays{scheduleNum}(dataIdx).sampleIndex = (sampleIndex:(sampleIndex + numValues - 1))';
            RSK.dataArrays{scheduleNum}(dataIdx).datasetId = ones(numValues, 1);
            RSK.dataArrays{scheduleNum}(dataIdx).scheduleId = scheduleNum * ones(numValues, 1);

            % Update the counters
            currentId = currentId + numValues;
            sampleIndex = sampleIndex + numValues;
        end
    end

    % Option D: sync RSK.data snapshot at function exit
    RSK.data = RSK.dataArrays{1};
end