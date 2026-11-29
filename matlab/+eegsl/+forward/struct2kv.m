function kv = struct2kv(s)
%STRUCT2KV Convert scalar structure fields into FieldTrip name/value pairs.
if ~isstruct(s) || ~isscalar(s)
    error('eegsl:Forward:Options','FieldTrip options must be a scalar struct.');
end
fields = fieldnames(s);
kv = cell(1,2*numel(fields));
for k = 1:numel(fields)
    kv{2*k-1} = fields{k};
    kv{2*k} = s.(fields{k});
end
end
