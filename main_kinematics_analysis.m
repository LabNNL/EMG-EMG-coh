% main_kinematics_analysis.m
% Kinematics branch: gait parameters per cycle (manipulation check), and
% walking speed as a covariate of coherence. See docs/gait_manipulation_check.md.
%
% Each step runs only if its switch in C.parameters_running (config/config_emg.m)
% is true. Requires the C3D files, stage a outputs (*_RAW_CYCLES_CONCAT.mat),
% stage f outputs (FINAL_PAIRED_SIGNALS_<BAND>.mat) and, for gait_stats, stage h.

clc; clear; close all;

C = config_emg();
R = C.parameters_running;
F = C.paths.functions;

% {run switch, function folder, step function, label}
stages = {
    R.run_kinematics_build,    F.kinematics_analysis, 'build_kinematics_for_coherence_cycles',   'build kinematics for coherence cycles (old, replaced by gait_*)'
    R.run_kinematics_analysis, F.kinematics_analysis, 'analyze_kinematics_for_coherence_cycles', 'analyze kinematics (old, replaced by gait_*)'
    R.run_gait_extract,        F.kinematics_analysis, 'gait_extract_cycles',      'gait parameters of every cycle (C3D files)'
    R.run_gait_tables,         F.kinematics_analysis, 'gait_participant_tables',  'gait tables: all cycles and coherence cycles'
    R.run_gait_stats,          F.kinematics_analysis, 'gait_stats',               'gait models and speed sensitivity of coherence'
    R.run_gait_figures,        F.kinematics_analysis, 'gait_figures',             'gait figures'
};

run_pipeline_stages(stages, 'Kinematics branch', {C.paths.results_dir, C.paths.mat_dir});
