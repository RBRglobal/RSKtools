function RSK = readsamplingdetails(RSK)

% READSAMPLINGDETAILS - Read the sampling details of a file.
%
% Syntax:  [RSK] = READSAMPLINGDETAILS(RSK)
%
% Reads the table that contains the sampling detail, this depends on the
% mode of the file. Possible modes are ddsampling, directional, fetching or
% continuous. The change happened in RSK schema v1.13.8. 
%
% Inputs:
%    RSK - Structure containing some logger metadata.
%
% Outputs:
%    RSK - Structure containing previously present logger metadata as well
%          as sampling details.
%
% See also: readheaderfull, RSKopen.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-03-30

version = RSK.dbInfo.version;
for i = 1:RSK.scheduleNumber
    mode = lower(RSK.schedules(i).mode);
    tables = doSelect(RSK, 'SELECT name FROM sqlite_master WHERE type="table"');

    if iscompatibleversion(RSK, 1, 13, 8)
        if strcmpi(mode, 'ddsampling')
            modetable = 'directional';
            modename = modetable;
        elseif strcmpi(mode, 'fetching')
            return
        else
            if str2double(version(1)) >= 3 
                modename = lower(mode);
                modetable = "schedule" + upper(mode(1)) + lower(mode(2:end));
            else
                modetable = mode;
                modename = modetable;
            end
        end
        if any(strcmpi({tables.name}, modetable))
            RSK.(modename) = doSelect(RSK, ['select * from ' char(modetable)]);
        end
    end
end

end