% VC1B_CROSSTALK_UNCHECKED  Validity check 1b (read-only): runs stage f's own
% cross-talk QC (apply_crosstalk_qc_to_final_signals) on the analysed
% TAprox_TAdist pair signals that stage f never checked (included in a band
% dataset but not overall; listed by vc1_crosstalk), on that band's signals.
% The QC tables go to Results/validity_checks/vc1_crosstalk/unchecked/, plots off;
% stage f outputs are not touched.

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg();
outDir = fullfile(C.paths.results_dir, 'validity_checks', 'vc1_crosstalk');
U = readtable(fullfile(outDir, 'ANALYSED_TA_ROWS_CHECKED.csv'), 'TextType', 'string');
U = U(~U.crosstalk_checked, :);
C.f_final_signals.crosstalk.out_dir = fullfile(outDir, 'unchecked');
C.f_final_signals.crosstalk.plot_dir = fullfile(outDir, 'unchecked');
C.f_final_signals.crosstalk.out_xlsx = fullfile(outDir, 'unchecked', 'CROSSTALK_QC_TABLE.xlsx');
C.f_final_signals.crosstalk.out_suspicious_xlsx = fullfile(outDir, 'unchecked', 'CROSSTALK_QC_SUSPICIOUS.xlsx');
C.f_final_signals.crosstalk.plot.enable = false;
for i = 1:height(U)
    band = "GAMMA"; if ~isnan(U.HighBeta_AUC_norm(i)), band = "HIGHBETA"; end
    f = strrep(C.f_final_signals.io.out_mat, 'FINAL_PAIRED_SIGNALS.mat', "FINAL_PAIRED_SIGNALS_" + band + ".mat");
    v = "FINAL_PAIRED_SIGNALS_" + band;
    L = load(f, v); P = L.(v).(U.subject(i)).(U.condition(i)).(U.leg(i)).TAprox_TAdist; clear L
    P.included_for_analysis = true;   % so that the overall mode reads this band's signals
    S = struct(); S.(U.subject(i)).(U.condition(i)).(U.leg(i)).TAprox_TAdist = P;
    Tsum = table(U.subject(i), U.condition(i), U.leg(i), "TAprox_TAdist", true, true, true, 'VariableNames', ...
        {'subject','condition','leg','pair_name','included_for_analysis','included_for_analysis_highbeta','included_for_analysis_gamma'});
    [~, ~, T] = apply_crosstalk_qc_to_final_signals(S, Tsum, C);
    disp(T(:, {'subject','age_group','condition','leg','n_samples','central_spike_lag_ms','central_spike_width_ms', ...
        'central_spike_prominence','central_spike_valid','mean_coh_broad','rectified_zero_lag_corr','raw_zero_lag_corr', ...
        'suspicious_crosstalk','suspicion_reason'}));
end
