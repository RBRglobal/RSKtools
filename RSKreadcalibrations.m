function RSK = RSKreadcalibrations(RSK)

% RSKreadcalibrations - Read the calibrations table of a .rsk file.
%
% Syntax:  RSK = RSKreadcalibrations(RSK)
%
% Adds the calibrations field and coefficients to the RSK structure. In
% version 1.13.4 of the RSK schema, the coefficients table is separate
% from the calibrations table. Here, we combine them into one table or
% simply open the calibrations table and adjust the timestamps.
%
% Inputs:
%    [Required] - RSK - Structure containing the logger metadata returned by RSKopen.
%
% Outputs:
%    RSK - Structure containing previously present logger metadata as well
%          as calibrations including coefficients.
%
% See also: RSKopen.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-03-30


tables = doSelect(RSK, 'SELECT name FROM sqlite_master WHERE type="table"');
tableNames = {tables.name};

% Check for calibration table 
% Pre-3.0.0 and some 3.0.0: 'calibrations' (plural)
% 3.0.0+ and 3.2.0: 'calibration' (singular)
hasCalibrations = any(strcmpi(tableNames, 'calibrations'));
hasCalibration = any(strcmpi(tableNames, 'calibration'));

if ~hasCalibrations && ~hasCalibration
    RSKerror('The rsk file does not have calibration table.')
end

% Determine which table name to use
if hasCalibrations
    calibTableName = 'calibrations';
else
    calibTableName = 'calibration';
end

% As of RSK v1.13.4 coefficients is it's own table. We add it back into calibration to be consistent with previous versions.
RSK = coef2cal(RSK);

% For older versions (< 1.13.4), read directly from calibrations table
if ~iscompatibleversion(RSK, 1, 13, 4)
    % Check which timestamp field exists
    calColumns = doSelect(RSK, ['PRAGMA table_info(' calibTableName ')']);
    calFieldNames = {calColumns.name};
    if any(strcmpi(calFieldNames, 'tstamp'))
        tstampField = 'tstamp';
    else
        tstampField = 'timestamp';
    end
    
    RSK.calibrations = doSelect(RSK, ['select * from ' calibTableName]);
    tstampstruct = doSelect(RSK, ['select `' tstampField '`/1.0 as tstamp from ' calibTableName]);
    for ndx = 1:length(RSK.calibrations)
        RSK.calibrations(ndx).tstamp = rsktime2datenum(tstampstruct(ndx).tstamp);

        for k=0:23
            n = sprintf('c%d', k);
            
            if(~isfield(RSK.calibrations, n))
                RSK.calibrations(ndx).(n) = [];
            end
        end
    end
    
    if isfield(RSK.calibrations, 'instrumentID')
        RSK.calibrations = rmfield(RSK.calibrations, 'instrumentID');
    end
end

end
