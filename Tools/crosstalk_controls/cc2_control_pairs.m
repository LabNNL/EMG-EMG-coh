% CC2_CONTROL_PAIRS  Cross-talk control E (read-only): coherence between
% distant muscles (TA vs triceps surae).
%
% docs/validity_checks.md §3.5 option E. TA and SOL/GM are antagonists on
% opposite sides of the shank, so little true common drive is expected
% between them in 20-60 Hz. If a TA electrode and a SOL/GM electrode share
% the same zero-lag, inverted-polarity component, and show the same age
% gradient, as TAprox-TAdist, the component is not specific to the TA:
% volume conduction across the leg, a common reference or the acquisition
% chain. If the control pairs sit near the floor, with no age effect, the
% TA-TA component is local to the TA.
%
% Data: for every leg x surface present in both pairs of a band dataset
% (both included after the cross-talk QC), the cycles kept in BOTH pairs
% (both muscles of both pairs clean in their own POI). The four muscles are
% wavelet-transformed with stage g's compute_pair_tfr on one shared set of
% transform segments (build_transform_segments on the merged keep and QC
% masks), then 10 evenly spaced cycles (select_equalized_cycle_mask, as
% N_common = 10) give six pairs on the same cycles:
%   TAprox-TAdist, SOL-GM (the analysed pairs, on these matched cycles)
%   TAprox-SOL, TAprox-GM, TAdist-SOL, TAdist-GM (controls)
% Per pair: AUC_norm (stage g's POI metric) over the TA POI (60->20 %) and
% the SOL-GM POI (0->60 %), and the phase of the band-averaged cross-spectrum
% over each window (|phase| near 180 deg = inverted zero-lag component).
% Models: the stage h primary model per pair x band (cc_fit_primary), Holm
% across the 12 models of each window.
%
% Reads   mat_data/mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS_<BAND>.mat (stage f)
%         Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/T_subject_after_leg_average.csv
% Writes  Results/crosstalk_controls/cc2_control_pairs/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(here); addpath(fullfile(here, '..', 'validity_checks'));   % cc_fit_primary, vc_style
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'crosstalk_controls', 'cc2_control_pairs');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 'cc2.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('cc2_control_pairs  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

W = C.g_coherence.params;
GP = C.g_coherence.group_plot;
nT = W.n_interp_time; tp = linspace(0, 100, nT);
Ncyc = 10;
bands = reshape(string(C.shared_wavelet.band_names), 1, []);
win = struct('TA', C.physio.phase_windows_pct.TAprox_TAdist, 'SOL', C.physio.phase_windows_pct.SOL_GM);
% muscles: 1 TAprox, 2 TAdist, 3 SOL, 4 GM
pairDef = {"TAprox_TAdist", 1, 2; "SOL_GM", 3, 4; "TAprox_SOL", 1, 3; "TAprox_GM", 1, 4; "TAdist_SOL", 2, 3; "TAdist_GM", 2, 4};
pairNames = string(pairDef(:, 1))';

ROW = {}; SKIP = {};
tStart = tic;
for b = bands
    DS = get_dataset_specific_coherence_settings(char(upper(b)), W, GP);
    F = load_final_paired_signals_file(C.f_final_signals.io.out_mat_band.(b));
    for s = string(fieldnames(F))'
        for c = string(fieldnames(F.(s)))'
            for l = string(fieldnames(F.(s).(c)))'
                Q = F.(s).(c).(l);
                if ~isfield(Q, 'TAprox_TAdist') || ~isfield(Q, 'SOL_GM'), continue; end
                PT = Q.TAprox_TAdist; PS = Q.SOL_GM;
                if ~isfield(PT, 'included_after_crosstalk') || ~PT.included_after_crosstalk || ...
                   ~isfield(PS, 'included_after_crosstalk') || ~PS.included_after_crosstalk
                    continue;
                end
                % same cycles, runs and signal lengths in both pairs
                if ~isequal(PT.cycle_starts(:), PS.cycle_starts(:)) || ~isequal(PT.cycle_ends(:), PS.cycle_ends(:)) || ...
                   ~isequaln(PT.cycle_run_id(:), PS.cycle_run_id(:)) || numel(PT.original_signal_1) ~= numel(PS.original_signal_1)
                    SKIP(end+1, :) = {b, s, c, l, "cycles_or_runs_differ"}; %#ok<AGROW>
                    continue;
                end
                keep = logical(PT.pair_cycle_keep_mask(:)) & logical(PS.pair_cycle_keep_mask(:));
                if sum(keep) < Ncyc
                    SKIP(end+1, :) = {b, s, c, l, "fewer_than_10_common_cycles"}; %#ok<AGROW>
                    continue;
                end
                Pc = PT;
                Pc.pair_cycle_keep_mask = keep;
                gk = logical(PT.general_keep_mask_muscle1(:)) & logical(PT.general_keep_mask_muscle2(:)) & ...
                     logical(PS.general_keep_mask_muscle1(:)) & logical(PS.general_keep_mask_muscle2(:));
                Pc.general_keep_mask_muscle1 = gk; Pc.general_keep_mask_muscle2 = gk;
                mq = struct('bad_burst_overlap_segments', {cell(numel(keep), 1)});
                for cc = 1:numel(keep)
                    segsAll = zeros(0, 2);
                    for QQ = {PT.muscle1_cycle_qc, PT.muscle2_cycle_qc, PS.muscle1_cycle_qc, PS.muscle2_cycle_qc}
                        if isfield(QQ{1}, 'bad_burst_overlap_segments') && numel(QQ{1}.bad_burst_overlap_segments) >= cc
                            segsAll = [segsAll; QQ{1}.bad_burst_overlap_segments{cc}]; %#ok<AGROW>
                        end
                    end
                    mq.bad_burst_overlap_segments{cc} = segsAll;
                end
                Pc.muscle1_cycle_qc = mq; Pc.muscle2_cycle_qc = mq;
                kept = find(keep);
                st = PT.cycle_starts(kept); en = PT.cycle_ends(kept); len = en - st + 1;
                cs = [1; cumsum(len(1:end-1)) + 1]; ce = cumsum(len);
                Tseg = table(kept(:), st(:), en(:), len(:), cs, ce, cs, ce, PT.cycle_run_id(kept(:)), ...
                    'VariableNames', {'cycle_number', 'original_cycle_start_idx', 'original_cycle_end_idx', 'cycle_length_samples', ...
                    'final_concat_start_idx_signal1', 'final_concat_end_idx_signal1', ...
                    'final_concat_start_idx_signal2', 'final_concat_end_idx_signal2', 'run_id'});
                sig = {PT.original_signal_1(:), PT.original_signal_2(:), PS.original_signal_1(:), PS.original_signal_2(:)};
                xc = cellfun(@(x) cell2mat(arrayfun(@(k) x(st(k):en(k)), (1:numel(kept))', 'UniformOutput', false)), sig, 'UniformOutput', false);
                Args = WaveletParameters(DS.FreqMin_this, DS.FreqMax_this, W.Resolution, W.WaveNumber, PT.fs);
                TF = cell(1, 4);
                PA = Pc; PA.original_signal_1 = sig{1}; PA.original_signal_2 = sig{2};
                PB = Pc; PB.original_signal_1 = sig{3}; PB.original_signal_2 = sig{4};
                [TF{1}, TF{2}, ~, ~, period] = compute_pair_tfr(xc{1}, xc{2}, Tseg, PA, W, Args);
                [TF{3}, TF{4}] = compute_pair_tfr(xc{3}, xc{4}, Tseg, PB, W, Args);
                Freq = 1 ./ period;
                em = select_equalized_cycle_mask(true(height(Tseg), 1), Ncyc, W.cycle_equalization, s, c, l, "matched");
                idx = find(em); n = numel(idx);
                SA = repmat({0}, 1, 4); SXp = repmat({0}, 1, size(pairDef, 1));
                for k = 1:n
                    r = idx(k);
                    I = cell(1, 4);
                    for m = 1:4
                        I{m} = local_interp(TF{m}(:, Tseg.final_concat_start_idx_signal1(r):Tseg.final_concat_end_idx_signal1(r)), nT);
                        SA{m} = SA{m} + abs(I{m}).^2;
                    end
                    for ip = 1:size(pairDef, 1)
                        SXp{ip} = SXp{ip} + I{pairDef{ip, 2}} .* conj(I{pairDef{ip, 3}});
                    end
                end
                inB = freq_in_band(Freq, W.FreqBands.(b));
                for ip = 1:size(pairDef, 1)
                    m1 = pairDef{ip, 2}; m2 = pairDef{ip, 3};
                    coh = abs(SXp{ip} / n).^2 ./ ((SA{m1} / n) .* (SA{m2} / n));
                    coh(~isfinite(coh)) = NaN; coh(coh < 0) = 0; coh(coh > 1) = 1;
                    aTA = local_auc_window(coh, Freq, win.TA, C, DS, b);
                    aSOL = local_auc_window(coh, Freq, win.SOL, C, DS, b);
                    wTA = local_win(tp, win.TA); wSOL = local_win(tp, win.SOL);
                    phTA = rad2deg(angle(sum(SXp{ip}(inB, wTA), 'all')));
                    phSOL = rad2deg(angle(sum(SXp{ip}(inB, wSOL), 'all')));
                    ROW(end+1, :) = {b, s, string(C.groups(char(s))), c, l, pairNames(ip), n, sum(keep), aTA, aSOL, phTA, phSOL}; %#ok<AGROW>
                end
            end
        end
        fprintf('  %s %s, %.0f s\n', b, s, toc(tStart));
    end
end

R = cell2table(ROW, 'VariableNames', {'band', 'subject', 'age_group', 'condition', 'leg', 'pair_name', 'n_cycles', ...
    'n_common_kept_cycles', 'auc_ta_poi', 'auc_sol_poi', 'phase_ta_poi_deg', 'phase_sol_poi_deg'});
writetable(R, fullfile(outDir, 'CC2_LEG_PAIR_METRICS.csv'));
if ~isempty(SKIP)
    SK = cell2table(SKIP, 'VariableNames', {'band', 'subject', 'condition', 'leg', 'reason'});
    writetable(SK, fullfile(outDir, 'CC2_SKIPPED.csv'));
    fprintf('\nSkipped legs: %s\n', strjoin(compose('%s %s: %d', string(groupsummary(SK, {'band', 'reason'}).band), ...
        string(groupsummary(SK, {'band', 'reason'}).reason), groupsummary(SK, {'band', 'reason'}).GroupCount), '; '));
end
for b = bands
    fprintf('%s: %d legs x surfaces with matched cycles, %d participants\n', b, sum(R.band == b & R.pair_name == "TAprox_TAdist"), ...
        numel(unique(R.subject(R.band == b))));
end

%% Descriptives
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
rows = {};
for b = bands
    for p = pairNames
        for a = ["ALL", ageOrder]
            sel = R.band == b & R.pair_name == p & (a == "ALL" | R.age_group == a);
            ph = deg2rad(R.phase_ta_poi_deg(sel));
            rows(end+1, :) = {b, p, a, sum(sel), mean(R.auc_ta_poi(sel)), mean(R.auc_sol_poi(sel)), ...
                rad2deg(angle(mean(exp(1i * ph)))), abs(mean(exp(1i * ph))), mean(abs(R.phase_ta_poi_deg(sel)) > 135)}; %#ok<AGROW>
        end
    end
end
T1 = cell2table(rows, 'VariableNames', {'band', 'pair', 'age_group', 'n_legs', 'mean_auc_ta_poi', 'mean_auc_sol_poi', ...
    'circ_mean_phase_ta_poi_deg', 'phase_resultant_R', 'frac_abs_phase_gt135'});
writetable(T1, fullfile(outDir, 'CC2_SUMMARY.csv'));
fprintf('\n== Matched cycles: AUC_norm and phase per pair (floor 1/N = 0.10) ==\n');
disp(T1(T1.age_group == "ALL", :));
fprintf('\n== TA-POI AUC_norm by age group ==\n');
disp(unstack(T1(T1.age_group ~= "ALL", {'band', 'pair', 'age_group', 'mean_auc_ta_poi'}), 'mean_auc_ta_poi', 'age_group'));

%% Models
L = unique(R(:, {'subject', 'age_group', 'condition', 'leg', 'pair_name'}), 'rows');
L.key = L.subject + "|" + L.condition + "|" + L.leg + "|" + L.pair_name;
R.key = R.subject + "|" + R.condition + "|" + R.leg + "|" + R.pair_name;
for b = bands
    for v = ["auc_ta_poi", "auc_sol_poi"]
        x = nan(height(L), 1);
        rb = R(R.band == b, :);
        [ok, i] = ismember(L.key, rb.key);
        x(ok) = rb.(v)(i(ok));
        L.(b + "_" + v) = x;
    end
end
M1 = cc_fit_primary(L, C, "auc_ta_poi", "TA POI (60->20 %)");
M2 = cc_fit_primary(L, C, "auc_sol_poi", "SOL-GM POI (0->60 %)");
M = [M1; M2];
writetable(M, fullfile(outDir, 'CC2_MODELS.csv'));
fprintf('\n== Primary model per pair on matched cycles (Holm across the 12 models of each window) ==\n');
disp(M(:, {'model_set', 'pair_name', 'metric', 'n_rows', 'n_subjects', 'mean_dv', 'est_age_per_sd', 'p_age', 'p_age_holm', ...
    'p_condition_holm', 'p_age_condition_holm'}));

%% Figure: TA-POI AUC by age group per pair, and phase distributions
St = vc_style();
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1300 720]);
tl = tiledlayout(f, numel(bands), 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for ib = 1:numel(bands)
    ax = nexttile(tl); hold(ax, 'on');
    Y = zeros(numel(pairNames), numel(ageOrder));
    for ip = 1:numel(pairNames)
        for ia = 1:numel(ageOrder)
            Y(ip, ia) = T1.mean_auc_ta_poi(T1.band == bands(ib) & T1.pair == pairNames(ip) & T1.age_group == ageOrder(ia));
        end
    end
    hb = bar(ax, Y, 'grouped', 'EdgeColor', 'none');
    for ia = 1:numel(ageOrder), hb(ia).FaceColor = St.age_cols(ia, :); end
    yline(ax, 0.1, ':', '1/N', 'Color', St.ink, 'LabelHorizontalAlignment', 'left');
    set(ax, 'XTick', 1:numel(pairNames), 'XTickLabel', strrep(pairNames, '_', '–'), 'XColor', St.ink, 'YColor', St.ink);
    ax.YGrid = 'on'; ax.GridColor = St.grid; ylim(ax, [0 1.12 * max(Y(:))]);
    ylabel(ax, 'AUC_{norm}, POI du TA'); title(ax, sprintf('%s : cohérence par paire (mêmes cycles)', bands(ib)), 'FontWeight', 'normal', 'Color', St.ink);
    if ib == 1, legend(hb, display_label(ageOrder, C), 'Location', 'northeast', 'Box', 'off', 'FontSize', 8); end
    ax = nexttile(tl); hold(ax, 'on');
    for ip = 1:numel(pairNames)
        ph = R.phase_ta_poi_deg(R.band == bands(ib) & R.pair_name == pairNames(ip));
        ph = mod(ph + 360, 360);   % 0..360, so that 180 is central
        swarmchart(ax, ip * ones(size(ph)), ph, 6, St.ink, 'filled', 'MarkerFaceAlpha', 0.35, 'XJitterWidth', 0.6);
    end
    yline(ax, 180, '-', 'Color', St.ink, 'LineWidth', 1);
    set(ax, 'XTick', 1:numel(pairNames), 'XTickLabel', strrep(pairNames, '_', '–'), 'YTick', 0:90:360, 'XColor', St.ink, 'YColor', St.ink);
    ylim(ax, [0 360]); ax.YGrid = 'on'; ax.GridColor = St.grid;
    ylabel(ax, 'Phase du spectre croisé, POI du TA (°)');
    title(ax, sprintf('%s : phase par jambe (180° = composante inversée à décalage nul)', bands(ib)), 'FontWeight', 'normal', 'Color', St.ink);
end
exportgraphics(f, fullfile(outDir, 'CC2_CONTROL_PAIRS.png'), 'Resolution', 150);
close(f);

fprintf('\nDone in %.0f s. Outputs in %s\n', toc(tStart), outDir);
diary off

%% Local functions
function in = local_win(tp, Wp)
    if Wp.start_pct <= Wp.end_pct, in = tp >= Wp.start_pct & tp <= Wp.end_pct;
    else, in = tp >= Wp.start_pct | tp <= Wp.end_pct; end
end

function I = local_interp(T, nT)
% Same time normalisation as compute_cycle_interpolated_coherence_core.
    [X, Y] = meshgrid(1:size(T, 2), 1:size(T, 1));
    [Xq, Yq] = meshgrid(linspace(1, size(T, 2), nT), 1:size(T, 1));
    I = interp2(X, Y, T, Xq, Yq, 'spline');
end

function a = local_auc_window(coh, Freq, Wp, C, DS, band)
% Stage g's POI metric (compute_pair_poi_coherence_metrics) over window Wp.
    C.physio.phase_windows_pct.WINDOW = Wp;
    m = compute_pair_poi_coherence_metrics(coh, Freq, 'WINDOW', C, DS.FreqBands_this, DS.FullBandRange_this, false);
    a = m.auc_coherence_poi_norm.(char(band));
end
