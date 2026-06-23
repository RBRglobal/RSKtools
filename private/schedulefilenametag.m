function frag = schedulefilenametag(RSK, scheduleId)

% schedulefilenametag - Build the export-filename schedule fragment from a
% schedule label.
%
% Syntax:  frag = schedulefilenametag(RSK, scheduleId)
%
% Returns the '_schedule_<sanitized_label>' fragment used to disambiguate
% per-schedule export filenames (RSK2CSV, RSK2ODV) on multi-schedule files.
% The fragment uses the schedule LABEL (RSK.schedules(scheduleId).label),
% sanitized by replacing every character not in [A-Za-z0-9_-] with '_' (so
% 's.CTD' -> 's_CTD'). The internal numeric schedule id is NEVER used.
%
% The fragment is '' for a single-schedule file (RSK.scheduleNumber <= 1) or
% when the schedule has no label, so the base filename is left unqualified.
%
% Inputs:
%    [Required] - RSK        - RSK structure with RSK.schedules and
%                              RSK.scheduleNumber.
%               - scheduleId - Index into RSK.schedules of the schedule being
%                              exported.
%
% Output:
%    frag - '_schedule_<sanitized_label>' on a multi-schedule file with a
%           label, otherwise ''.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com

frag = '';
if RSK.scheduleNumber > 1 && isfield(RSK.schedules, 'label') ...
        && ~isempty(RSK.schedules(scheduleId).label)
    label = RSK.schedules(scheduleId).label;
    sanitized = regexprep(label, '[^A-Za-z0-9_-]', '_');
    frag = ['_schedule_' sanitized];
end

end
