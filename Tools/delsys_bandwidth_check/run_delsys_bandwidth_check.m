% RUN_DELSYS_BANDWIDTH_CHECK  Which Delsys bandwidth mode was used, and is the
% 8-20 Hz EMG muscle activity or movement artifact? Read-only check of the
% data; it changes no pipeline output. Findings: docs/delsys_bandwidth_check.md.
%
% Writes  Results/acquisition_audit/delsys_bandwidth_check/
%
%   s1_s2_metadata             every C3D parameter searched for a mode or bandwidth;
%                              the EMG chain per participant                     (~5 min)
%   s3_filter_shape            raw-EMG spectra (all / quiet / burst samples) and
%                              high-pass fits, incl. the published Delsys modes  (~5 min)
%   s3b_linear_figure          the same spectra on a linear frequency axis
%   s4_artifact                EMG vs the same sensor's accelerometer; where in the
%                              gait cycle the 8-30 Hz EMG-EMG coherence sits     (~22 min)
%                              (reads the archived alpha_beta_gamma stage f/g outputs)
%   s4b_cycle_profile_figure   the gait-cycle figure, redrawn from saved results
%
% Run from the repository root:  run('Tools/delsys_bandwidth_check/run_delsys_bandwidth_check.m')

here = fileparts(mfilename('fullpath'));
for s = ["s1_s2_metadata", "s3_filter_shape", "s3b_linear_figure", "s4_artifact"]
    run(fullfile(here, s + ".m"));   % s4_artifact draws s4b_cycle_profile_figure itself
end
