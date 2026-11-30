function record = validate_fieldtrip_install(cfg)
%VALIDATE_FIELDTRIP_INSTALL Explicitly probe installed SimBio transfer reuse.
if nargin < 1 || isempty(cfg), cfg = struct(); end
fp = eegsl.forward.fieldtrip_install_fingerprint();
record = struct('schema_version',1,'status','fieldtrip_unavailable','passed',false, ...
    'install',fp,'probe',[],'transfer_guard_diagnostic',[], ...
    'link_seconds',NaN,'n_mesh_elements',NaN,'matlab_version',version, ...
    'created_utc',char(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd''T''HH:mm:ss''Z''')), ...
    'error',struct('identifier','','message',''));
if ~fp.available, return; end
record.status = 'probe_in_progress';
eegsl.forward.persist_fieldtrip_validation(cfg,record);
if ~isfield(cfg,'progress'), cfg.progress = eegsl.default_config().progress; end
logger = eegsl.common.ProgressLogger(cfg.progress);
cleanup = onCleanup(@()delete(logger)); %#ok<NASGU>
try
    if exist('ft_hastoolbox','file') ~= 2 || ~ft_hastoolbox('simbio',0,1)
        record.status = 'simbio_unavailable';
    else
        logger.event('FieldTrip validation: mesh');
        [i,j,k] = ndgrid(1:33,1:33,1:33);
        r = 4*sqrt((i-17).^2+(j-17).^2+(k-17).^2);
        tissue = zeros(33,33,33,'uint8');
        tissue(r<=44) = 1;
        tissue(r>44 & r<=52) = 2;
        tissue(r>52 & r<=60) = 3;
        seg = struct('tissue',tissue,'tissuelabel',{{'brain','skull','scalp'}}, ...
            'dim',[33 33 33], ...
            'transform',[4 0 0 -68;0 4 0 -68;0 0 4 -68;0 0 0 1], ...
            'unit','mm');
        meshCfg = struct('method','hexahedral','tissue',{{'brain','skull','scalp'}}, ...
            'downsample',1,'shift',0);
        mesh = ft_prepare_mesh(meshCfg,seg);
        if isfield(mesh,'hex'), record.n_mesh_elements = size(mesh.hex,1);
        elseif isfield(mesh,'elem'), record.n_mesh_elements = size(mesh.elem,1);
        else, error('eegsl:Forward:ProbeMesh','Probe mesh has no recognized element field.'); end
        probeCfg = cfg;
        probeCfg.forward = struct('engine','simbio');
        logger.event('FieldTrip validation: head model');
        hm = eegsl.forward.build_headmodel(mesh,struct('brain',0.33,'skull',0.01,'scalp',0.43),probeCfg);
        theta = (0:7)'*45;
        pos = 60*[cosd(30)*cosd(theta),cosd(30)*sind(theta),sind(30)*ones(8,1)];
        labels = arrayfun(@(n)sprintf('E%d',n),1:8,'UniformOutput',false)';
        elec = struct('elecpos',pos,'chanpos',pos,'label',{labels},'unit','mm');
        logger.event('FieldTrip validation: sensor link');
        [linked,projected,linkInfo] = eegsl.forward.link_sensors(hm,elec,probeCfg);
        record.link_seconds = linkInfo.elapsed_seconds;
        source = struct('pos',[0 0 10;20 0 5;-15 10 -5], ...
            'inside',true(3,1),'unit','mm');
        logger.event('FieldTrip validation: transfer reuse probe');
        record.probe = eegsl.forward.probe_transfer_reuse(linked,projected,source);
        record.passed = record.probe.passed;
        record.status = 'probed';
        try
            record.transfer_guard_diagnostic = eegsl.forward.check_transfer_guard();
        catch err
            record.transfer_guard_diagnostic = struct('found',false,'file','','line',NaN, ...
                'fieldtrip_available',true,'error_identifier',err.identifier,'error_message',err.message);
        end
    end
catch err
    record.status = 'probe_error';
    record.error = struct('identifier',err.identifier,'message',err.message);
end
% Reject installation changes during the probe rather than storing stale proof.
after = eegsl.forward.fieldtrip_install_fingerprint();
if ~strcmp(fp.key,after.key)
    record.status = 'probe_error';
    record.passed = false;
    record.error = struct('identifier','eegsl:Forward:InstallationChanged', ...
        'message','FieldTrip installation changed during validation.');
end
eegsl.forward.persist_fieldtrip_validation(cfg,record);
end
