% S7_SENSITIVITY_MODELS  Artifact band audit, step 7 (read-only).
%
% Does the primary analysis hold under the corrections examined in steps 4-6?
% For every variant, the per-leg AUC_norm of the stage h input table
% (T_row_before_leg_average.csv) is replaced, legs are averaged within
% subject x age group x condition x pair exactly as h_build_tables does, age
% is taken from the stage h subject table (AgeYears_z), and the primary model
%   DV ~ AgeYears_z * condition + (1|subject)
% is fitted per pair and band with stage h's own functions (fit_h_lme,
% get_lme_term_stats: effects coding, REML, Satterthwaite), Holm-adjusted per
% term across the 4 models (apply_pairwise_p_correction), as in
% h_continuous_age_models.
%
% Variants
%   reference        as in the statistics (must reproduce CONTINUOUS_AGE_LME_TABLE.csv)
%   drop_flagged     signals with an outlier cycle (step 4: |robust z| > 4 and
%                    |delta| >= 0.01): AUC without their most influential cycle
%   drop_dominant    signals with a cycle carrying > 30% of a channel's band power
%                    (step 4): AUC without that cycle
%   highpass18       extra 18 Hz high-pass before the wavelet (step 5)
%   surrogate_excess AUC minus the mean cycle-shuffled AUC (step 6)
%   surrogate_delta  AUC of coherence above the pixelwise 95th percentile of the
%                    cycle-shuffled surrogates (step 6; stage g's surrogate_delta)
% The surrogate variants are on a different scale (coupling above the floor),
% so their estimates are not comparable in size with the others; their p-values are.
%
% Reads   Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/{T_row_before_leg_average,T_subject_after_leg_average,CONTINUOUS_AGE_LME_TABLE}.csv
%         Results/artifact_band_audit/step4_cycle_influence/S4_{CYCLE,SIGNAL}_INFLUENCE.csv
%         Results/artifact_band_audit/step5_leakage_highpass/S5_SIGNAL_AUC_ORIGINAL_VS_HIGHPASS.csv
%         Results/artifact_band_audit/step6_cycle_locked_surrogate/S6_SIGNAL_SURROGATE.csv
% Writes  Results/artifact_band_audit/step7_sensitivity_models/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(fullfile(here, '..', 'validity_checks'));   % vc_style
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
HC = C.h_stats;
outDir = fullfile(C.paths.results_dir, 'artifact_band_audit', 'step7_sensitivity_models');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 's7.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('s7_sensitivity_models  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

tDir = HC.io.tables_dir;
aDir = fullfile(C.paths.results_dir, 'artifact_band_audit');
TR = readtable(fullfile(tDir, 'T_row_before_leg_average.csv'), 'TextType', 'string');
TS = readtable(fullfile(tDir, 'T_subject_after_leg_average.csv'), 'TextType', 'string');
REF = readtable(fullfile(tDir, 'CONTINUOUS_AGE_LME_TABLE.csv'), 'TextType', 'string');
S4c = readtable(fullfile(aDir, 'step4_cycle_influence', 'S4_CYCLE_INFLUENCE.csv'), 'TextType', 'string');
S4s = readtable(fullfile(aDir, 'step4_cycle_influence', 'S4_SIGNAL_INFLUENCE.csv'), 'TextType', 'string');
S5 = readtable(fullfile(aDir, 'step5_leakage_highpass', 'S5_SIGNAL_AUC_ORIGINAL_VS_HIGHPASS.csv'), 'TextType', 'string');
S6 = readtable(fullfile(aDir, 'step6_cycle_locked_surrogate', 'S6_SIGNAL_SURROGATE.csv'), 'TextType', 'string');
if isstring(S4c.flag), S4c.flag = S4c.flag == "true" | S4c.flag == "1"; else, S4c.flag = logical(S4c.flag); end

bands = reshape(string(C.shared_wavelet.band_names), 1, []);
dvs = string(HC.analysis.dv_list);
pairs = reshape(string(HC.analysis.pairs_to_analyze), 1, []);
assert(all(ismember(bands + "_AUC_norm", dvs)), 'dv_list does not match the bands');
TR.key = TR.subject + "|" + TR.condition + "|" + TR.leg + "|" + TR.pair_name;
key = @(T) T.subject + "|" + T.condition + "|" + T.leg + "|" + T.pair_name;
fprintf('Model: DV ~ AgeYears_z * condition + (1|subject) | coding %s, %s, DF %s | Holm across %d models\n', ...
    HC.lme.dummy_var_coding, HC.lme.fit_method, HC.lme.df_method, numel(pairs) * numel(bands));

%% Per-leg values of each variant
variants = ["reference", "drop_flagged", "drop_dominant", "highpass18", "surrogate_excess", "surrogate_delta"];
VAL = struct();
for v = variants
    VAL.(v) = struct();
    for b = bands
        x = TR.(b + "_AUC_norm");
        switch v
            case "reference"
                % as is
            case "drop_flagged"
                sb = S4s(S4s.band == b, :);
                flaggedSig = unique(key(S4c(S4c.flag & S4c.band == b, :)));
                sb = sb(ismember(key(sb), flaggedSig), :);
                [ok, i] = ismember(TR.key, key(sb));
                x(ok) = sb.auc_without_that_cycle(i(ok));
            case "drop_dominant"
                cb = S4c(S4c.band == b, :);
                cb.share = max(cb.band_power_share_1, cb.band_power_share_2);
                cb = sortrows(cb, 'share', 'descend');
                [~, first] = unique(key(cb), 'stable');
                cb = cb(first, :);
                cb = cb(cb.share > 0.3, :);
                [ok, i] = ismember(TR.key, key(cb));
                x(ok) = cb.auc_loo(i(ok));
            case "highpass18"
                sb = S5(S5.band == b, :);
                [ok, i] = ismember(TR.key, key(sb));
                x(:) = NaN; x(ok) = sb.auc_highpass18(i(ok));
            case "surrogate_excess"
                sb = S6(S6.band == b, :);
                [ok, i] = ismember(TR.key, key(sb));
                x(:) = NaN; x(ok) = sb.auc_excess(i(ok));
            case "surrogate_delta"
                sb = S6(S6.band == b, :);
                [ok, i] = ismember(TR.key, key(sb));
                x(:) = NaN; x(ok) = sb.auc_delta_pixel(i(ok));
        end
        nChanged = sum(abs(x - TR.(b + "_AUC_norm")) > 1e-12 | isnan(x) ~= isnan(TR.(b + "_AUC_norm")));
        fprintf('%-17s %-9s: %d / %d leg rows differ from the reference\n', v, b, nChanged, sum(~isnan(TR.(b + "_AUC_norm"))));
        VAL.(v).(b) = x;
    end
end

%% Fit the primary model for every variant
% same categoricals (and hence row order) as h_build_tables
TRc = TR(:, {'subject', 'age_group', 'condition', 'pair_name'});
TRc.subject   = categorical(string(TRc.subject));
TRc.age_group = categorical(string(TRc.age_group), C.plotting.age_order, C.plotting.age_order, 'Ordinal', true);
TRc.condition = categorical(string(TRc.condition), C.plotting.condition_order, C.plotting.condition_order, 'Ordinal', true);
TRc.pair_name = categorical(string(TRc.pair_name), HC.analysis.pairs_to_analyze, HC.analysis.pairs_to_analyze, 'Ordinal', true);
groupVars = {'subject', 'age_group', 'condition', 'pair_name'};
G = findgroups(TRc(:, groupVars));
Tsub0 = unique(TRc(:, groupVars), 'rows');
[~, ia] = unique(TS.subject);
ageMap = containers.Map(cellstr(TS.subject(ia)), num2cell(TS.AgeYears_z(ia)));
ageSD = containers.Map(cellstr(TS.subject(ia)), num2cell(TS.AgeYears(ia)));
Tsub0.AgeYears_z = cellfun(@(s) ageMap(s), cellstr(Tsub0.subject));
ageYears = cellfun(@(s) ageSD(s), cellstr(TS.subject(ia)));
sdYears = std(ageYears, 'omitnan');

rows = {};
for v = variants
    Tsub = Tsub0;
    for b = bands
        Tsub.(b + "_AUC_norm") = splitapply(@(x) mean(x, 'omitnan'), VAL.(v).(b), G);
    end
    vRows = {};
    for p = pairs
        Tp = Tsub(Tsub.pair_name == p, :);
        Tp.condition = removecats(Tp.condition); Tp.subject = removecats(Tp.subject);
        for b = bands
            dv = char(b + "_AUC_norm");
            Tm = Tp(~isnan(Tp.(dv)) & ~isnan(Tp.AgeYears_z), :);
            formula = sprintf('%s ~ AgeYears_z * condition + (1|subject)', dv);
            lme = fit_h_lme(Tm, formula, HC);
            sA = get_lme_term_stats(lme, HC, 'AgeYears_z');
            sC = get_lme_term_stats(lme, HC, 'condition');
            sI = get_lme_term_stats(lme, HC, 'AgeYears_z:condition');
            vRows(end+1, :) = {v, p, string(dv), height(Tm), numel(unique(Tm.subject)), sA.estimate, sA.ci_low, sA.ci_high, ...
                sA.estimate / sdYears, sA.p, sC.p, sI.p}; %#ok<AGROW>
        end
    end
    Tv = cell2table(vRows, 'VariableNames', {'variant', 'pair_name', 'metric', 'n_rows', 'n_subjects', 'est_age_per_sd', ...
        'ci_low_age_per_sd', 'ci_high_age_per_sd', 'est_age_per_year', 'p_age', 'p_condition', 'p_age_condition'});
    for pv = ["p_age", "p_condition", "p_age_condition"]
        s = apply_pairwise_p_correction(struct('p', num2cell(Tv.(pv))), 'holm');
        Tv.(pv + "_holm") = [s.p]';
    end
    rows = [rows; table2cell(Tv)]; %#ok<AGROW>
    vn = Tv.Properties.VariableNames;
end
T = cell2table(rows, 'VariableNames', vn);
writetable(T, fullfile(outDir, 'S7_SENSITIVITY_TABLE.csv'));

%% Check the reference against the stage h table
R0 = T(T.variant == "reference", :);
[ok, i] = ismember(R0.pair_name + "|" + R0.metric, REF.pair_name + "|" + REF.metric);
fprintf('\nCHECK reference vs CONTINUOUS_AGE_LME_TABLE (%d / %d models matched): max |diff| p_age %.1e, p_condition %.1e, p_interaction %.1e, est_age %.1e, Holm p_age %.1e, n_rows equal %d\n', ...
    sum(ok), height(R0), max(abs(R0.p_age(ok) - REF.p_age_linear(i(ok)))), max(abs(R0.p_condition(ok) - REF.p_condition(i(ok)))), ...
    max(abs(R0.p_age_condition(ok) - REF.p_age_condition(i(ok)))), max(abs(R0.est_age_per_sd(ok) - REF.est_age_per_sd(i(ok)))), ...
    max(abs(R0.p_age_holm(ok) - REF.p_age_linear_holm(i(ok)))), all(R0.n_rows(ok) == REF.n_rows(i(ok))));

%% Print
fprintf('\n== Holm-adjusted p-values per variant (age | condition | interaction) ==\n');
disp(T(:, {'variant', 'pair_name', 'metric', 'n_rows', 'est_age_per_sd', 'p_age_holm', 'p_condition_holm', 'p_age_condition_holm'}));

W = unstack(T(:, {'variant', 'pair_name', 'metric', 'p_age_holm'}), 'p_age_holm', 'variant');
fprintf('\n== Holm p, age ==\n'); disp(W);
W2 = unstack(T(:, {'variant', 'pair_name', 'metric', 'p_condition_holm'}), 'p_condition_holm', 'variant');
fprintf('\n== Holm p, condition ==\n'); disp(W2);
writetable(W, fullfile(outDir, 'S7_HOLM_P_AGE_WIDE.csv'));
writetable(W2, fullfile(outDir, 'S7_HOLM_P_CONDITION_WIDE.csv'));

%% Figure: age estimate (per SD of age) with 95% CI, and Holm p, per model and variant
St = vc_style();
models = unique(T.pair_name + " " + erase(T.metric, "_AUC_norm"), 'stable');
vCol = [0.25 0.25 0.25; 0.30 0.45 0.70; 0.45 0.62 0.85; 0.93 0.55 0.13; 0.55 0.35 0.65; 0.75 0.55 0.85];
vLab = ["Référence", "Sans cycles aberrants", "Sans cycle dominant", "Passe-haut 18 Hz", "Moins surrogate (moyenne)", "Au-dessus du surrogate P95"];
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1250 460]);
tl = tiledlayout(f, 1, numel(models), 'TileSpacing', 'compact', 'Padding', 'compact');
for im = 1:numel(models)
    ax = nexttile(tl); hold(ax, 'on');
    for iv = 1:numel(variants)
        r = T(T.variant == variants(iv) & T.pair_name + " " + erase(T.metric, "_AUC_norm") == models(im), :);
        errorbar(ax, iv, r.est_age_per_sd, r.est_age_per_sd - r.ci_low_age_per_sd, r.ci_high_age_per_sd - r.est_age_per_sd, ...
            'o', 'Color', vCol(iv, :), 'MarkerFaceColor', vCol(iv, :), 'LineWidth', 1.3, 'CapSize', 4);
        text(ax, iv, r.ci_high_age_per_sd, sprintf('  p=%.3g', r.p_age_holm), 'Rotation', 90, 'FontSize', 7, 'Color', St.ink);
    end
    yline(ax, 0, '-', 'Color', St.grid);
    set(ax, 'XTick', 1:numel(variants), 'XTickLabel', vLab, 'XTickLabelRotation', 40, 'XColor', St.ink, 'YColor', St.ink, 'FontSize', 8);
    ax.YGrid = 'on'; ax.GridColor = St.grid; xlim(ax, [0.4 numel(variants) + 0.6]);
    yl = ylim(ax); ylim(ax, [yl(1), yl(2) + 0.35 * diff(yl)]);
    title(ax, strrep(models(im), '_', '–'), 'FontWeight', 'normal', 'Color', St.ink);
    if im == 1, ylabel(ax, 'Effet de l''âge (AUC_{norm} par écart-type d''âge, IC 95 %)'); end
end
exportgraphics(f, fullfile(outDir, 'S7_AGE_EFFECT_BY_VARIANT.png'), 'Resolution', 150);
close(f);

fprintf('\nDone. Outputs in %s\n', outDir);
diary off
