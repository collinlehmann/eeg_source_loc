function assert_transfer_pairing(linked, elec, expectedId)
%ASSERT_TRANSFER_PAIRING Require the electrodes paired with a linked FEM model.
if nargin < 3, expectedId = ''; end
if ~isstruct(linked) || ~isfield(linked,'eegsl_transfer_electrode_id') || ...
        isempty(linked.eegsl_transfer_electrode_id)
    error('eegsl:Forward:TransferElectrodeMissing', ...
        'Pass the linked head model and projected electrodes returned by link_sensors.');
end
actualId = eegsl.common.content_hash(elec);
if ~strcmp(actualId,linked.eegsl_transfer_electrode_id) || ...
        (~isempty(expectedId) && ~strcmp(actualId,expectedId))
    error('eegsl:Forward:TransferElectrodeMismatch', ...
        'Electrodes do not match the linked head model.');
end
end
