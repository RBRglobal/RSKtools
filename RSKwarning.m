function RSKwarning(warningMessage, varargin)

% RSKwarning - Display a warning message.
%
% Syntax:  RSKwarning(warningMessage)
%          RSKwarning(formatString, arg1, arg2, ...)
%
% Behaves like MATLAB's built-in warning() in that additional arguments
% are passed through sprintf for printf-style formatting. Callers can
% therefore write either
%
%     RSKwarning('Plain text message')
%
% or
%
%     RSKwarning('Could not derive sea pressure using the %s library', lib)
%
% Inputs:
%    [Required] - warningMessage - Plain text or sprintf format string.
%    [Optional] - varargin       - Values substituted into the format
%                                  string when present.

p = inputParser;
addRequired(p, 'warningMessage', @ischar);
parse(p, warningMessage)
warningMessage = p.Results.warningMessage;

if ~isempty(varargin)
    warningMessage = sprintf(warningMessage, varargin{:});
end

disp(warningMessage)

end

