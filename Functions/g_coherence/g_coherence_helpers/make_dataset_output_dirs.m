function datasetDirs = make_dataset_output_dirs(datasetName, IO, PL, GP, FP, W) %#ok<INUSD>
% MAKE_DATASET_OUTPUT_DIRS  Paths of the per-dataset plot and QC folders.
% Only the paths: each folder is created (ensure_dir) just before something is
% written into it, so plots that are switched off leave no empty folders.

    datasetDirs = struct();

    % ---------- Per-entry plot folders ----------
    datasetDirs.individualDir  = fullfile(PL.individual_plots_dir, char(datasetName));
    datasetDirs.beforeAfterDir = fullfile(PL.before_after_plots_dir, char(datasetName));

    % ---------- Group / final plot folders ----------
    datasetDirs.groupDir = fullfile(GP.dir, char(datasetName));
    datasetDirs.finalDir = fullfile(FP.dir, char(datasetName));

    % ---------- QC folders (base directory from the config) ----------
    datasetDirs.qcDir = fullfile(W.qc_edge.dir, char(datasetName));
    datasetDirs.outerCycleDiagDir = fullfile(datasetDirs.qcDir, 'outer_cycle_diagnostics');
end
