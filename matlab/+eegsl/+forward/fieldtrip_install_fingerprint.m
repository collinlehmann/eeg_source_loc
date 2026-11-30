function fp = fieldtrip_install_fingerprint(action)
%FIELDTRIP_INSTALL_FINGERPRINT Identify FieldTrip transfer-reuse source files.
if nargin < 1, action = ''; end
if isstring(action) && isscalar(action), action = char(action); end
if ~ischar(action)
    error('eegsl:Forward:FingerprintAction','Fingerprint action must be text.');
end
persistent versionWarnings
if isempty(versionWarnings)
    versionWarnings = containers.Map('KeyType','char','ValueType','logical');
end
if strcmp(action,'reset_warnings')
    versionWarnings = containers.Map('KeyType','char','ValueType','logical');
    fp = [];
    return;
elseif ~isempty(action)
    error('eegsl:Forward:FingerprintAction','Unknown fingerprint action: %s.',action);
end
fp = struct('available',false,'root','','version','','version_error','','files', ...
    struct('name',{},'path',{},'hash',{}),'key','');
vs = which('ft_prepare_vol_sens');
if isempty(vs), return; end
fp.available = true;
forwardDir = fileparts(vs);
fp.root = fileparts(forwardDir);
if exist('ft_version','file') == 2
    try
        fp.version = char(string(ft_version));
    catch err
        fp.version_error = err.message;
        warningKey = ['message-' eegsl.common.content_hash(err.message)];
        if ~isKey(versionWarnings,warningKey)
            versionWarnings(warningKey) = true;
            warning('eegsl:Forward:FieldTripVersion', ...
                'Could not determine FieldTrip version: %s',err.message);
        end
    end
end
sb = which('sb_transfer');
if isempty(sb), sb = fullfile(fp.root,'external','simbio','sb_transfer.m'); end
lf = which('ft_prepare_leadfield');
candidates = {'ft_prepare_vol_sens',vs; ...
    'ft_prepare_leadfield',lf; ...
    'ft_compute_leadfield',which('ft_compute_leadfield'); ...
    'prepare_headmodel',fullfile(fileparts(lf),'private','prepare_headmodel.m'); ...
    'sb_transfer',sb; ...
    'leadfield_simbio',fullfile(forwardDir,'private','leadfield_simbio.m'); ...
    'sb_rhs_venant',simbio_file(fp.root,'sb_rhs_venant'); ...
    'sb_find_elec',simbio_file(fp.root,'sb_find_elec'); ...
    'sb_calc_vecx',simbio_file(fp.root,'sb_calc_vecx'); ...
    'calc_stiff_matrix_val',simbio_file(fp.root,'calc_stiff_matrix_val')};
for k = 1:size(candidates,1)
    file_path = candidates{k,2};
    hash = '';
    if ~isempty(file_path) && isfile(file_path)
        fid = fopen(file_path,'r');
        if fid < 0, error('eegsl:Forward:FingerprintRead','Cannot read %s.',file_path); end
        cleanup = onCleanup(@()fclose(fid)); %#ok<NASGU>
        hash = eegsl.common.content_hash(fread(fid,Inf,'*uint8'));
        clear cleanup;
    else
        file_path = '';
    end

    fp.files(end+1) = struct('name',candidates{k,1},'path',file_path,'hash',hash); %#ok<AGROW>
end
fp.key = eegsl.common.content_hash(struct('version',fp.version,'matlab_version',version, ...
    'names',{{fp.files.name}},'hashes',{{fp.files.hash}}));
end

function file_path = simbio_file(root,name)
file_path = which(name);
if isempty(file_path)
    folder = fullfile(root,'external','simbio');
    candidates = {fullfile(folder,[name '.' mexext]),fullfile(folder,[name '.m'])};
    for candidate_index = 1:numel(candidates)
        if isfile(candidates{candidate_index})
            file_path = candidates{candidate_index};
            return;
        end
    end
end
end
