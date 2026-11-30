function fp = fieldtrip_install_fingerprint()
%FIELDTRIP_INSTALL_FINGERPRINT Identify FieldTrip transfer-reuse source files.
fp = struct('available',false,'root','','version','','files', ...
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
        warning('eegsl:Forward:FieldTripVersion','Could not determine FieldTrip version: %s',err.message);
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
    path = candidates{k,2};
    hash = '';
    if ~isempty(path) && isfile(path)
        fid = fopen(path,'r');
        if fid < 0, error('eegsl:Forward:FingerprintRead','Cannot read %s.',path); end
        cleanup = onCleanup(@()fclose(fid)); %#ok<NASGU>
        hash = eegsl.common.content_hash(fread(fid,Inf,'*uint8'));
        clear cleanup;
    else
        path = '';
    end

    fp.files(end+1) = struct('name',candidates{k,1},'path',path,'hash',hash); %#ok<AGROW>
end

function path = simbio_file(root,name)
path = which(name);
if isempty(path)
    folder = fullfile(root,'external','simbio');
    candidates = {fullfile(folder,[name '.' mexext]),fullfile(folder,[name '.m'])};
    for k = 1:numel(candidates)
        if isfile(candidates{k}), path = candidates{k}; return; end
    end
end
end
fp.key = eegsl.common.content_hash(struct('version',fp.version,'matlab_version',version, ...
    'names',{{fp.files.name}},'hashes',{{fp.files.hash}}));
end
