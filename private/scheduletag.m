function tag = scheduletag(RSK, scheduleId, prep)

% scheduletag - Build a user-facing schedule qualifier from a schedule label.
%
% Syntax:  tag = scheduletag(RSK, scheduleId)
%          tag = scheduletag(RSK, scheduleId, prep)
%
% Returns a leading-space schedule qualifier suitable for embedding in
% user-facing text (log entries, warnings, errors, plot labels), e.g.
% ' for schedule s.CTD'. The qualifier uses the schedule LABEL
% (RSK.schedules(scheduleId).label) and NEVER the internal numeric schedule
% id.
%
% The qualifier is OMITTED (returns '') when there is nothing meaningful to
% name: when the file is single-schedule (RSK.scheduleNumber <= 1) or the
% target schedule has no label. Callers should phrase the surrounding text so
% it still reads correctly when the tag is empty (no dangling words or double
% spaces) -- e.g. sprintf('Sea pressure%s derived...', scheduletag(RSK, id)).
%
% Inputs:
%    [Required] - RSK        - RSK structure with RSK.schedules and
%                              RSK.scheduleNumber.
%               - scheduleId - Index into RSK.schedules of the schedule being
%                              named.
%    [Optional] - prep       - Preposition placed before 'schedule', e.g.
%                              'for', 'on', 'in'. Default 'for'.
%
% Output:
%    tag - ' <prep> schedule <label>' when there is a label to show on a
%          multi-schedule file, otherwise ''.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com

if nargin < 3 || isempty(prep)
    prep = 'for';
end

tag = '';
if RSK.scheduleNumber > 1 && isfield(RSK.schedules, 'label') ...
        && ~isempty(RSK.schedules(scheduleId).label)
    tag = [' ' prep ' schedule ' RSK.schedules(scheduleId).label];
end

end
