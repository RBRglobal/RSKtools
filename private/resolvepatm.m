function patm_list = resolvepatm(RSK, patm, schedule_list, data_list)

% resolvepatm - Resolve the patm input of RSKderiveseapressure into a
% per-schedule cell array, mirroring the pyRSKtools behaviour.
%
% Syntax: patm_list = resolvepatm(RSK, patm, schedule_list, data_list)
%
% Inputs:
%    RSK           - RSK structure.
%    patm          - atmospheric pressure input. May be:
%                      []                  - use the instrument's atmospheric
%                                            pressure parameter (or the
%                                            10.1325 dbar default) for every
%                                            schedule.
%                      scalar              - the same value for every schedule.
%                      numeric vector      - a variable (per-sample)
%                                            atmospheric pressure for a SINGLE
%                                            selected schedule; its length must
%                                            match that schedule's flattened
%                                            data length.
%                      cell array          - one entry (scalar or vector) per
%                                            selected schedule.
%    schedule_list - vector of schedule IDs being derived.
%    data_list     - cell array of each schedule's (cross-filled) data.
%
% Outputs:
%    patm_list - 1-by-N cell array (N = numel(schedule_list)); each element
%                is a scalar or a column vector matching that schedule's
%                data length.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com

    n = numel(schedule_list);

    % Case 1: empty -> instrument/default atmospheric pressure for every schedule.
    if isempty(patm)
        patm_list = repmat({getatmosphericpressure(RSK)}, 1, n);
        return
    end

    % Case 2: scalar -> the same value for every schedule.
    if isnumeric(patm) && isscalar(patm)
        patm_list = repmat({patm}, 1, n);
        return
    end

    % Case 4: cell array -> one patm (scalar or vector) per schedule.
    if iscell(patm)
        if numel(patm) ~= n
            RSKerror(['When patm is a cell array, its length (%d) must match ' ...
                      'the number of selected schedules (%d).'], numel(patm), n);
        end
        patm_list = cell(1, n);
        for i = 1:n
            patm_list{i} = checkpatm(RSK, patm{i}, data_list{i}, schedule_list(i));
        end
        return
    end

    % Case 3: numeric vector -> variable patm for a SINGLE selected schedule.
    if isnumeric(patm) && isvector(patm)
        if n ~= 1
            RSKerror(['A single patm vector was provided, but %d schedules are ' ...
                      'selected. Provide one patm vector per schedule (cell ' ...
                      'array), or select a single schedule.'], n);
        end
        patm_list = {checkpatm(RSK, patm, data_list{1}, schedule_list(1))};
        return
    end

    RSKerror('Unsupported patm input: expected a scalar, a numeric vector, or a cell array.');
end


function pv = checkpatm(RSK, pv, data, scheduleId)
% Validate one schedule's patm; return it as a scalar or a column vector.
    if isscalar(pv)
        return
    end
    if ~isnumeric(pv) || ~isvector(pv)
        RSKerror('patm%s must be a scalar or a numeric vector.', scheduletag(RSK, scheduleId));
    end
    if numel(data) ~= 1
        RSKerror(['patm%s is a vector; use RSKreaddata to flatten ' ...
                  'that schedule into a single time series first.'], scheduletag(RSK, scheduleId));
    end
    if length(data.tstamp) ~= numel(pv)
        RSKerror(['patm vector length (%d) does not match the data ' ...
                  'length (%d)%s.'], numel(pv), length(data.tstamp), scheduletag(RSK, scheduleId));
    end
    pv = pv(:);
end
