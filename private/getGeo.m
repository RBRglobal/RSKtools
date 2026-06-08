function  [lat,lon] = getGeo(RSK,ndx,latitude,longitude, scheduleId)
    % Number of samples in the current cast. A per-sample latitude/longitude
    % vector (one value per sample) has this length and must be applied in
    % full; only a genuine per-cast vector (one value per cast) is indexed by
    % the cast number ndx.
    nsamples = size(RSK.dataArrays{scheduleId}(ndx).values, 1);

    if ~isempty(latitude) && length(latitude) == nsamples
        lat = latitude(:);
    elseif ~isempty(latitude) && length(latitude) > 1
        lat = latitude(ndx);
    elseif isempty(latitude) && isfield(RSK.dataArrays{scheduleId},'latitude')
        lat = RSK.dataArrays{scheduleId}(ndx).latitude;
    else
        lat = latitude;
    end

    if ~isempty(longitude) && length(longitude) == nsamples
        lon = longitude(:);
    elseif ~isempty(longitude) && length(longitude) > 1
        lon = longitude(ndx);
    elseif isempty(longitude) && isfield(RSK.dataArrays{scheduleId},'longitude')
        lon = RSK.dataArrays{scheduleId}(ndx).longitude;
    else
        lon = longitude;
    end
end