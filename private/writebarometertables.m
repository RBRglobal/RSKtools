function writebarometertables(RSK)

% writebarometertables - Create and populate the barometer/barometerData tables.
%
% Syntax:  writebarometertables(RSK)
%
% Writes RSK.barometer and RSK.barometerData into the barometer and
% barometerData tables (creating them and the timestamp index if needed) on the
% currently-open mksqlite connection. The caller is responsible for the
% schema-version bump and only calls this when a barometer is attached:
% RSK2RSKFULL persists at 3.3.0 (v3) and RSK2RSK at 2.19.0 (v2).
%
% Canonical DDL: barometer design spec section 6. mksqlite executes one
% statement per call.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com

mksqlite(['CREATE TABLE IF NOT EXISTS barometer (' ...
          'id INTEGER PRIMARY KEY, serialId TEXT, name TEXT, ' ...
          'sourceFile TEXT, importTimestamp LONG )']);
mksqlite(['CREATE TABLE IF NOT EXISTS barometerData (' ...
          'id INTEGER PRIMARY KEY, ' ...
          'barometerId INTEGER NOT NULL REFERENCES barometer(id), ' ...
          'timestamp LONG NOT NULL, pressure DOUBLE NOT NULL )']);
mksqlite(['CREATE INDEX IF NOT EXISTS idx_barometerData_timestamp ' ...
          'ON barometerData (timestamp)']);

% Scrub then write fresh rows.
mksqlite('DELETE FROM barometerData');
mksqlite('DELETE FROM barometer');

b = RSK.barometer;
% Coerce optional text fields ('' / missing) to char so mksqlite binds the
% column rather than erroring on [].
serialId   = barometerText(b, 'serialId');
name       = barometerText(b, 'name');
sourceFile = barometerText(b, 'sourceFile');
% importTimestamp is raw UTC ms held as a double; store as integer ms.
importTimestamp = sprintf('%.0f', b.importTimestamp);
mksqlite(['INSERT INTO barometer (id, serialId, name, sourceFile, importTimestamp) ' ...
          'VALUES (?, ?, ?, ?, ' importTimestamp ')'], ...
         b.id, serialId, name, sourceFile);

% barometerData: id 1..N, barometerId = the barometer row id, timestamp raw
% UTC ms (integer), pressure full double precision. Batch with a multi-row
% VALUES list; %.17g round-trips an IEEE-754 double exactly.
if isfield(RSK, 'barometerData') && ~isempty(RSK.barometerData)
    tstamp = RSK.barometerData.tstamp_ms(:);
    pressure = RSK.barometerData.pressure(:);
    nrows = numel(tstamp);
    barId = b.id;
    N = 5000;
    for batchStart = 1:N:nrows
        batchEnd = min(batchStart + N - 1, nrows);
        tuples = cell(1, batchEnd - batchStart + 1);
        for j = batchStart:batchEnd
            tuples{j - batchStart + 1} = sprintf('(%d,%d,%.0f,%.17g)', ...
                j, barId, tstamp(j), pressure(j));
        end
        mksqlite(['INSERT INTO barometerData (id, barometerId, timestamp, pressure) VALUES ' ...
                  strjoin(tuples, ',')]);
    end
end

end

function txt = barometerText(b, fieldName)
    % Return a char value safe for an mksqlite bind ('' -> '' char, never []).
    if isfield(b, fieldName) && ~isempty(b.(fieldName))
        txt = char(b.(fieldName));
    else
        txt = '';
    end
end
