function [results] = doSelect(RSK, sql)
    mksqlite('convertUTF8',0); 
    feature('DefaultCharacterSet','UTF-8');
    mksqlite('open', RSK.toolSettings.filename);
    results = mksqlite(sql);
    mksqlite('close')
    
end