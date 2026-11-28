% VC1_CROSSTALK  Validity check 1 (read-only): the cross-talk QC of stage f.
%
% Which TAprox-TAdist pair signals were excluded, whether every pair signal
% that reaches the statistics was checked, and the cumulant central-spike
% metrics per age group.
%
% Reads   Results/bands_<set>/f_cycle_level_qc_and_signal_rebuild/crosstalk_qc/CROSSTALK_QC_TABLE.xlsx
%         Results/bands_<set>/f_cycle_level_qc_and_signal_rebuild/FINAL_SIGNAL_SUMMARY.xlsx
%         Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/T_row_before_leg_average.csv
% Writes  Results/validity_checks/vc1_crosstalk/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'validity_checks', 'vc1_crosstalk');
if ~isfolder(outDir), mkdir(outDir); end
diary(fullfile(outDir, 'vc1.log')); diary on

fDir = fullfile(C.paths.band_results_dir, 'f_cycle_level_qc_and_signal_rebuild');
XT = readtable(fullfile(fDir, 'crosstalk_qc', 'CROSSTALK_QC_TABLE.xlsx'), 'TextType', 'string');
TS = readtable(fullfile(fDir, 'FINAL_SIGNAL_SUMMARY.xlsx'), 'TextType', 'string');
TR = readtable(fullfile(C.h_stats.io.tables_dir, 'T_row_before_leg_average.csv'), 'TextType', 'string');
fprintf('band set %s | crosstalk enable=%d modes=%s pairs=%s\n', C.analysis.band_set, ...
    C.f_final_signals.crosstalk.enable, strjoin(C.f_final_signals.crosstalk.analysis_modes), ...
    strjoin(C.f_final_signals.crosstalk.target_pairs));
fprintf('FINAL_SIGNAL_SUMMARY columns: %s\n', strjoin(string(TS.Properties.VariableNames), ' '));

key = @(T) T.subject + "|" + T.condition + "|" + T.leg + "|" + T.pair_name;

%% 1. excluded pair signals
S = XT(XT.suspicious_crosstalk == 1, :);
fprintf('\nCross-talk rows %d, suspicious %d\n', height(XT), height(S));
disp(S(:, {'subject','age_group','condition','leg','central_spike_lag_ms','central_spike_width_ms', ...
    'central_spike_prominence','mean_coh_broad','rectified_zero_lag_corr','raw_zero_lag_corr','suspicion_reason'}));
writetable(S, fullfile(outDir, 'EXCLUDED_BY_CROSSTALK.csv'));

%% 2. was every analysed TA pair signal checked?
TA = TR(TR.pair_name == "TAprox_TAdist", :);
chk = ismember(key(TA), key(XT));
TA.crosstalk_checked = chk;
TA.in_full = ~isnan(TA.HighBeta_AUC_norm) | ~isnan(TA.Gamma_AUC_norm);
fprintf('\nTAprox_TAdist rows reaching stage h: %d; with a cross-talk row: %d; without: %d\n', ...
    height(TA), sum(chk), sum(~chk));
if any(~chk)
    disp(TA(~chk, {'subject','age_group','condition','leg','HighBeta_AUC_norm','Gamma_AUC_norm', ...
        'HighBeta_n_cycles_used_for_metric','Gamma_n_cycles_used_for_metric'}));
end
inS = ismember(key(TA), key(S));
fprintf('Analysed TA rows that are flagged suspicious (must be 0): %d\n', sum(inS));
% the summary's own flags for the unchecked rows
if any(~chk) && ismember('included_for_analysis', TS.Properties.VariableNames)
    TSk = TS(ismember(key(TS), key(TA(~chk, :))), :);
    v = intersect(["subject","condition","leg","pair_name","included_for_analysis","included_for_analysis_highbeta", ...
        "included_for_analysis_gamma","excluded_by_crosstalk","included_after_crosstalk", ...
        "included_after_crosstalk_highbeta","included_after_crosstalk_gamma","n_valid_cycles"], ...
        string(TS.Properties.VariableNames), 'stable');
    disp(TSk(:, v));
end
writetable(TA(:, {'subject','age_group','condition','leg','crosstalk_checked','HighBeta_AUC_norm','Gamma_AUC_norm'}), ...
    fullfile(outDir, 'ANALYSED_TA_ROWS_CHECKED.csv'));

%% 3. central-spike metrics per age group, analysed TA legs
A = XT(ismember(key(XT), key(TA)), :);
A.abs_lag = abs(A.central_spike_lag_ms);
A.spike_within_1ms = A.central_spike_valid == 1 & A.abs_lag <= 1 & A.central_spike_width_ms <= 5;
A.spike_rule = A.central_spike_valid == 1 & A.abs_lag <= C.f_final_signals.crosstalk.thresholds.peak_abs_lag_ms & ...
    A.central_spike_width_ms <= C.f_final_signals.crosstalk.central_spike.max_width_ms;
A.age_group = categorical(A.age_group, C.plotting.age_order, 'Ordinal', true);
vars = {'central_spike_width_ms','central_spike_peak','central_spike_prominence','abs_lag','broad_peak_width_ms', ...
    'max_abs_cumulant_around_zero','rectified_zero_lag_corr','raw_zero_lag_corr','mean_coh_broad'};
G = groupsummary(A, 'age_group', {'median', @(x) prctile(x, 25), @(x) prctile(x, 75)}, vars);
G2 = groupsummary(A, 'age_group', 'sum', {'spike_within_1ms','spike_rule'});
G = join(G, G2(:, {'age_group','sum_spike_within_1ms','sum_spike_rule'}), 'Keys', 'age_group');
disp(G);
writetable(G, fullfile(outDir, 'CENTRAL_SPIKE_BY_AGE_GROUP.csv'));
writetable(A, fullfile(outDir, 'CENTRAL_SPIKE_ANALYSED_TA_LEGS.csv'));
fprintf('\nAnalysed TA legs with a spike that passes the shape rule: %d of %d (any |lag|<=1 ms: %d)\n', ...
    sum(A.spike_rule), height(A), sum(A.spike_within_1ms));
fprintf('Of these, max mean_coh_broad %.3f, max |rect corr| %.3f, max |raw corr| %.3f\n', ...
    max(A.mean_coh_broad(A.spike_rule)), max(abs(A.rectified_zero_lag_corr(A.spike_rule))), ...
    max(abs(A.raw_zero_lag_corr(A.spike_rule))));
fprintf('All analysed TA legs: max mean_coh_broad %.3f, max |rect corr| %.3f, max |raw corr| %.3f\n', ...
    max(A.mean_coh_broad), max(abs(A.rectified_zero_lag_corr)), max(abs(A.raw_zero_lag_corr)));

%% 4. do legs with a narrow spike (below the coherence/correlation thresholds) carry high TA coherence?
J = innerjoin(A, TA(:, {'subject','condition','leg','HighBeta_AUC_norm','Gamma_AUC_norm'}), 'Keys', {'subject','condition','leg'});
rows = {};
for a = string(C.plotting.age_order)
    for b = ["HighBeta_AUC_norm", "Gamma_AUC_norm"]
        m = string(J.age_group) == a & ~isnan(J.(b));
        sp = m & J.spike_rule; ns = m & ~J.spike_rule;
        rs = corr(J.(b)(m), J.mean_coh_broad(m), 'Type', 'Spearman');
        rc = corr(J.(b)(m), J.rectified_zero_lag_corr(m), 'Type', 'Spearman');
        rows(end+1, :) = {a, b, sum(m), sum(sp), mean(J.(b)(m)), mean(J.(b)(sp)), mean(J.(b)(ns)), rs, rc}; %#ok<SAGROW>
    end
end
K = cell2table(rows, 'VariableNames', {'age_group','metric','n_legs','n_spike','mean_all','mean_spike_legs', ...
    'mean_other_legs','spearman_vs_broad_coh','spearman_vs_rect_corr'});
disp(K);
writetable(K, fullfile(outDir, 'SPIKE_LEGS_VS_COHERENCE.csv'));

f = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 1300 420]);
tl = tiledlayout(f, 1, 3, 'TileSpacing', 'compact');
ST = vc_style(); cols = ST.age_cols; mk = ST.age_markers; ag = string(C.plotting.age_order);
ax = nexttile(tl); hold(ax, 'on');
for i = 1:4
    m = string(A.age_group) == ag(i);
    scatter(ax, A.central_spike_width_ms(m) + 0.15 * (i - 2.5), A.central_spike_prominence(m), 28, cols(i, :), mk{i}, 'filled', 'MarkerFaceAlpha', 0.7);
end
xline(ax, C.f_final_signals.crosstalk.central_spike.max_width_ms, '--'); yline(ax, C.f_final_signals.crosstalk.central_spike.min_prominence, '--');
xlabel(ax, 'central spike width (ms)'); ylabel(ax, 'spike prominence'); title(ax, 'Cumulant central spike, analysed TA legs');
legend(ax, ag, 'Location', 'northeast'); xlim(ax, [0 20]);
for k = 1:2
    b = ["HighBeta_AUC_norm", "Gamma_AUC_norm"]; b = b(k);
    ax = nexttile(tl); hold(ax, 'on');
    for i = 1:4
        m = string(J.age_group) == ag(i);
        scatter(ax, J.mean_coh_broad(m), J.(b)(m), 28, cols(i, :), mk{i}, 'filled', 'MarkerFaceAlpha', 0.7);
        s = m & J.spike_rule;
        scatter(ax, J.mean_coh_broad(s), J.(b)(s), 90, [0 0 0], 'o', 'LineWidth', 1.0);
    end
    xline(ax, C.f_final_signals.crosstalk.thresholds.mean_coh_broad, '--');
    xlabel(ax, 'broadband rectified coherence 10-80 Hz (whole signal)'); ylabel(ax, strrep(b, '_', ' '));
    title(ax, strrep(b, '_', ' ') + " vs cross-talk coherence"); subtitle(ax, 'black ring: narrow central spike passes the shape rule');
    if k == 1, legend(ax, ag, 'Location', 'southeast'); end
end
exportgraphics(f, fullfile(outDir, 'VC1_CROSSTALK.png'), 'Resolution', 150); close(f);

%% 5. dates: f run vs g and h inputs
d = @(f) string(datetime(dir(f).datenum, 'ConvertFrom', 'datenum'));
fprintf('\nCROSSTALK_QC_TABLE      %s\n', d(fullfile(fDir, 'crosstalk_qc', 'CROSSTALK_QC_TABLE.xlsx')));
fprintf('FINAL_PAIRED_SIGNALS    %s\n', d(C.f_final_signals.io.out_mat));
for ds = ["FULL","HIGHBETA","GAMMA"]
    fprintf('COHERENCE_RESULTS_%-8s %s\n', ds, d(fullfile(C.paths.coherence_dir, "COHERENCE_RESULTS_" + ds + ".mat")));
end
fprintf('T_row (stage h)         %s\n', d(fullfile(C.h_stats.io.tables_dir, 'T_row_before_leg_average.csv')));
diary off
