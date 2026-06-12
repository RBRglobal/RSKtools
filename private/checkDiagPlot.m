function [raw, diagndx] = checkDiagPlot(RSK, diagnostic, direction, castidx, scheduleId)

data = RSK.dataArrays{scheduleId};

if length(data) == 1 && ~isfield(data,'direction')
    RSKerror('Visualization mode only supports profiles, use RSKreadprofiles...')
end

raw = RSK; 
diagndx = getdataindex(RSK, diagnostic, direction,'scheduleId',scheduleId);

if any(strcmp({data.direction} ,'down')) && any(strcmp({data.direction} ,'up')) && (strcmp('both',direction) || isempty(direction))
    diagndx = getdataindex(RSK, diagnostic, 'down','scheduleId',scheduleId);
end

if any(~ismember(diagndx, castidx))
    RSKerror('Requested profile for diagnostic plot is not processed.')
end

end