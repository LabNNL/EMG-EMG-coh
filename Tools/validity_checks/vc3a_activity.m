% VC3A_ACTIVITY  Validity check 3 (read-only): is the coherence in the phase
% of interest computed while the muscles are active?
%
% For every pair signal of the FULL dataset (the 10 equalized cycles stage g
% uses), the stage c burst masks and envelopes of both muscles over those
% cycles, the stage g coherence map (Coherence_equalized), and:
%   - the fraction of the POI where each muscle, and both, are in a burst
%     (burst probability over the 10 cycles >= 0.5);
%   - the POI coherence split into co-active and not co-active points;
%   - the same for the 45-55% window (TA);
%   - the unrectified cross-correlation of the kept-cycle signals (zero-lag
%     value and the lag of the largest |peak| within +-20 ms), broadband and
%     20-60 Hz: a shared waveform at zero lag shows here with its sign.
% Also writes the equalized cycles with their trial and in-trial samples,
% for vc3b (EMG-accelerometer).
%
% Reads   FINAL_PAIRED_SIGNALS.mat (stage f), COHERENCE_RESULTS_FULL.mat (stage g),
%         <subj>_EMG_BURSTS.mat (stage c), GAIT_CYCLES.mat (gait steps)
% Writes  Results/validity_checks/vc3_activity/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'validity_checks', 'vc3_activity');
if ~isfolder(outDir), mkdir(outDir); end
diary(fullfile(outDir, 'vc3a.log')); diary on

fprintf('Loading stage f and g ...\n');
K = load(C.f_final_signals.io.out_mat, 'FINAL_PAIRED_SIGNALS'); FP = K.FINAL_PAIRED_SIGNALS;
K = load(fullfile(C.paths.coherence_dir, 'COHERENCE_RESULTS_FULL.mat'), 'COHERENCE_RESULTS'); CR = K.COHERENCE_RESULTS; clear K
G = load(C.gait.io.cycles_mat, 'GAIT_CYCLES'); GC = G.GAIT_CYCLES;
gkey = GC.subject + "|" + GC.condition + "|" + GC.leg + "|" + GC.trial_id + "|" + string(GC.hs_sample);

nT = C.g_coherence.params.n_interp_time; tp = linspace(0, 100, nT);
FB = C.shared_wavelet.FreqBands; bandNames = string(fieldnames(FB))';
win = [45 55]; iWin = tp >= win(1) & tp <= win(2);
fs0 = 2000; [bb, ab] = butter(4, [20 60] / (fs0 / 2), 'bandpass');

legRows = {}; cycRows = {}; PROF = struct([]);
for subj = string(fieldnames(CR))'
    if ~startsWith(subj, "CTL"), continue; end
    Lb = load(fullfile(C.paths.bursts_dir, subj + "_EMG_BURSTS.mat"), 'BURSTS_DET'); BD = Lb.BURSTS_DET.(subj);
    age = string(C.groups(char(subj)));
    for cond = string(intersect(fieldnames(CR.(subj)), {'Flat','Medium','High'}, 'stable'))'
        for leg = string(intersect(fieldnames(CR.(subj).(cond)), {'left','right'}, 'stable'))'
            for pair = string(fieldnames(CR.(subj).(cond).(leg)))'
                Q = CR.(subj).(cond).(leg).(pair);
                if ~isfield(Q, 'analysis_cycle_mask_equalized') || ~any(Q.analysis_cycle_mask_equalized), continue; end
                P = FP.(subj).(cond).(leg).(pair); Tseg = P.final_cycle_segments_table; fs = P.fs; assert(fs == fs0);
                eq = find(logical(Q.analysis_cycle_mask_equalized(:)));
                B1 = BD.(cond).(leg).(P.muscles{1}); B2 = BD.(cond).(leg).(P.muscles{2});
                same = numel(B1.signal) == numel(P.original_signal_1) && numel(B2.signal) == numel(P.original_signal_2) && ...
                    max(abs(B1.signal(:) - P.original_signal_1(:))) < 1e-9 * max(abs(B1.signal)) && ...
                    max(abs(B2.signal(:) - P.original_signal_2(:))) < 1e-9 * max(abs(B2.signal));
                assert(same, '%s %s %s %s: stage c signal is not stage f original_signal', subj, cond, leg, pair);
                n = numel(eq); bm1 = zeros(n, nT); bm2 = bm1; e1 = bm1; e2 = bm1; toPct = nan(n, 1); chsPct = nan(n, 1);
                for k = 1:n
                    r = eq(k); os = Tseg.original_cycle_start_idx(r); oe = Tseg.original_cycle_end_idx(r);
                    idx = round(linspace(os, oe, nT));
                    bm1(k, :) = B1.burst_mask(idx); bm2(k, :) = B2.burst_mask(idx);
                    e1(k, :) = B1.envelope(idx); e2(k, :) = B2.envelope(idx);
                    if Tseg.has_toe_off(r), toPct(k) = 100 * Tseg.toe_off_relative_idx_in_cycle(r) / Tseg.cycle_length_samples(r); end
                    % the cycle in its trial (stage a), for vc3b and the gait table
                    ic = find(B1.cycle_starts == os, 1);
                    tr = string(B1.trial_id(ic)); s0 = B1.orig_start(ic); s1 = B1.orig_end(ic);
                    g = find(gkey == subj + "|" + cond + "|" + leg + "|" + tr + "|" + string(s0), 1);
                    if ~isempty(g), chsPct(k) = 100 * (GC.contra_hs_sample(g) - s0) / (s1 - s0); end
                    cycRows(end+1, :) = {subj, cond, leg, pair, string(P.muscles{1}), string(P.muscles{2}), tr, s0, s1, k}; %#ok<SAGROW>
                end
                p1 = mean(bm1, 1); p2 = mean(bm2, 1); pc = mean(bm1 & bm2, 1);
                m1 = mean(e1, 1); m2 = mean(e2, 1); m1 = m1 / max(m1); m2 = m2 / max(m2);
                poi = false(1, nT); poi(Q.POI_Indices) = true;
                co = pc >= 0.5; act1 = p1 >= 0.5; act2 = p2 >= 0.5;
                coh = struct();
                for b = bandNames
                    sel = Q.Freq >= FB.(b)(1) & Q.Freq <= FB.(b)(2);
                    coh.(b) = mean(Q.Coherence_equalized(sel, :), 1, 'omitnan');
                end
                coh.G35_55 = mean(Q.Coherence_equalized(Q.Freq >= 35 & Q.Freq <= 55, :), 1, 'omitnan');
                % unrectified cross-correlation of the kept cycles (final concatenated signals)
                x1 = P.final_concatenated_signal_1(:); x2 = P.final_concatenated_signal_2(:);
                [xb0, xbl, xbp] = xc(x1, x2, fs); [xf0, xfl, xfp] = xc(filtfilt(bb, ab, x1), filtfilt(bb, ab, x2), fs);
                row = {subj, age, cond, leg, pair, n, mean(toPct, 'omitnan'), mean(chsPct, 'omitnan'), ...
                    mean(act1(poi)), mean(act2(poi)), mean(co(poi)), mean(pc(poi)), mean(~act1(poi) & ~act2(poi)), ...
                    mean(p1(iWin)), mean(p2(iWin)), mean(pc(iWin)), mean(m1(iWin)), mean(m2(iWin)), mean(m1(poi)), mean(m2(poi)), ...
                    xb0, xbl, xbp, xf0, xfl, xfp};
                for b = [bandNames, "G35_55"]
                    c = coh.(b);
                    row = [row, {mean(c(poi)), mean(c(poi & co)), mean(c(poi & ~co)), mean(c(iWin)), mean(c(~poi))}]; %#ok<AGROW>
                end
                legRows(end+1, :) = row; %#ok<SAGROW>
                E = struct('subject', subj, 'age', age, 'cond', cond, 'leg', leg, 'pair', pair, 'p1', p1, 'p2', p2, 'pc', pc, ...
                    'env1', m1, 'env2', m2, 'cohHB', coh.HighBeta, 'cohG', coh.Gamma, 'toPct', mean(toPct, 'omitnan'), ...
                    'chsPct', mean(chsPct, 'omitnan'));
                if isempty(PROF), PROF = E; else, PROF(end+1) = E; end %#ok<AGROW>
            end
        end
    end
    fprintf('  %s done\n', subj);
end
clear FP CR

v = {'subject','age_group','condition','leg','pair_name','n_cycles','toe_off_pct','contra_hs_pct', ...
    'poi_frac_m1_active','poi_frac_m2_active','poi_frac_coactive','poi_mean_coactive_prob','poi_frac_both_inactive', ...
    'win45_55_burstprob_m1','win45_55_burstprob_m2','win45_55_coactive_prob','win45_55_env_m1','win45_55_env_m2', ...
    'poi_env_m1','poi_env_m2', 'xcorr0_broad','xcorr_peaklag_ms_broad','xcorr_peak_broad', ...
    'xcorr0_20_60','xcorr_peaklag_ms_20_60','xcorr_peak_20_60'};
for b = [bandNames, "G35_55"]
    v = [v, b + ["_poi", "_poi_coactive", "_poi_not_coactive", "_win45_55", "_outside_poi"]]; %#ok<AGROW>
end
T = cell2table(legRows, 'VariableNames', cellstr(v));
writetable(T, fullfile(outDir, 'ACTIVITY_PER_LEG.csv'));
CY = cell2table(cycRows, 'VariableNames', {'subject','condition','leg','pair_name','muscle1','muscle2','trial_id','orig_start','orig_end','k'});
writetable(CY, fullfile(outDir, 'EQUALIZED_CYCLES.csv'));
save(fullfile(outDir, 'ACTIVITY_PROFILES.mat'), 'PROF', 'tp', '-v7.3');

%% group summaries: legs averaged within participant x condition, then participants x conditions
num = T.Properties.VariableNames(6:end);
S = groupsummary(T, {'subject','age_group','condition','pair_name'}, 'mean', num);
S.Properties.VariableNames = regexprep(S.Properties.VariableNames, '^mean_', '');
S.age_group = categorical(S.age_group, C.plotting.age_order, 'Ordinal', true);
GS = groupsummary(S, {'pair_name','age_group'}, 'mean', num);
GS.Properties.VariableNames = regexprep(GS.Properties.VariableNames, '^mean_', '');
writetable(GS, fullfile(outDir, 'ACTIVITY_BY_AGE_GROUP.csv'));
GSc = groupsummary(S, {'pair_name','age_group','condition'}, 'mean', num);
GSc.Properties.VariableNames = regexprep(GSc.Properties.VariableNames, '^mean_', '');
writetable(GSc, fullfile(outDir, 'ACTIVITY_BY_AGE_GROUP_CONDITION.csv'));
disp(GS(:, {'pair_name','age_group','GroupCount','toe_off_pct','contra_hs_pct','poi_frac_m1_active','poi_frac_m2_active', ...
    'poi_frac_coactive','poi_frac_both_inactive','HighBeta_poi','HighBeta_poi_coactive','HighBeta_poi_not_coactive', ...
    'Gamma_poi','Gamma_poi_coactive','Gamma_poi_not_coactive'}));
disp(GS(:, {'pair_name','age_group','win45_55_burstprob_m1','win45_55_burstprob_m2','win45_55_coactive_prob', ...
    'win45_55_env_m1','win45_55_env_m2','Gamma_win45_55','G35_55_win45_55','G35_55_poi','HighBeta_win45_55'}));
disp(GS(:, {'pair_name','age_group','xcorr0_broad','xcorr_peaklag_ms_broad','xcorr_peak_broad','xcorr0_20_60','xcorr_peaklag_ms_20_60','xcorr_peak_20_60'}));
X = groupsummary(T, {'pair_name','age_group'}, @(x) mean(x < 0), {'xcorr0_broad','xcorr0_20_60'});
X2 = groupsummary(T, {'pair_name','age_group'}, @(x) mean(abs(x) <= 1), {'xcorr_peaklag_ms_broad','xcorr_peaklag_ms_20_60'});
disp(join(X, X2, 'Keys', {'pair_name','age_group'}));
writetable(join(X, X2, 'Keys', {'pair_name','age_group'}), fullfile(outDir, 'XCORR_SIGN_AND_LAG.csv'));

%% figure: activity and coherence over the cycle, per pair x age group (participants x surfaces averaged)
ST = vc_style(); ages = string(C.plotting.age_order);
for pair = string(C.h_stats.analysis.pairs_to_analyze)
    mus = erase(string(split(pair, "_")), "EMG_");
    f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1500 900]);
    tl = tiledlayout(f, 3, numel(ages), 'TileSpacing', 'compact', 'Padding', 'compact');
    Wp = C.physio.phase_windows_pct.(char(pair));
    for row = 1:3
        for ia = 1:numel(ages)
            ax = nexttile(tl, (row - 1) * numel(ages) + ia); hold(ax, 'on'); grid(ax, 'on'); ax.GridColor = ST.grid;
            sel = string({PROF.pair}) == pair & string({PROF.age}) == ages(ia);
            Pk = PROF(sel);
            shade_poi(ax, Wp, row);
            switch row
                case 1
                    plot(ax, tp, part_mean(Pk, 'p1'), '-', 'Color', ST.age_cols(1, :), 'LineWidth', 2);
                    plot(ax, tp, part_mean(Pk, 'p2'), '-', 'Color', ST.age_cols(2, :), 'LineWidth', 2);
                    plot(ax, tp, part_mean(Pk, 'pc'), '-', 'Color', [0 0 0], 'LineWidth', 1.5);
                    ylim(ax, [0 1]); if ia == 1, ylabel(ax, 'burst probability'); end
                    title(ax, sprintf('%s (%d participants)', ages(ia), numel(unique(string({Pk.subject})))), 'FontWeight', 'normal');
                    if ia == numel(ages), legend(ax, [mus(1); mus(2); "both"], 'Location', 'northeast'); end
                case 2
                    plot(ax, tp, part_mean(Pk, 'env1'), '-', 'Color', ST.age_cols(1, :), 'LineWidth', 2);
                    plot(ax, tp, part_mean(Pk, 'env2'), '-', 'Color', ST.age_cols(2, :), 'LineWidth', 2);
                    ylim(ax, [0 1]); if ia == 1, ylabel(ax, 'envelope / peak'); end
                case 3
                    plot(ax, tp, part_mean(Pk, 'cohHB'), '-', 'Color', ST.age_cols(3, :), 'LineWidth', 2);
                    plot(ax, tp, part_mean(Pk, 'cohG'), '-', 'Color', ST.age_cols(4, :), 'LineWidth', 2);
                    yline(ax, 0.1, ':', '1/N', 'Color', ST.ink, 'LabelHorizontalAlignment', 'left');
                    ylim(ax, [0.05 0.35]); xlabel(ax, '% gait cycle'); if ia == 1, ylabel(ax, 'coherence (stage g map)'); end
                    if ia == numel(ages), legend(ax, ["HighBeta", "Gamma"], 'Location', 'northeast'); end
            end
            xline(ax, median([Pk.toPct], 'omitnan'), '--', 'TO', 'Color', ST.ink, 'HandleVisibility', 'off');
            xline(ax, median([Pk.chsPct], 'omitnan'), ':', 'cHS', 'Color', ST.ink, 'HandleVisibility', 'off');
            xlim(ax, [0 100]);
        end
    end
    title(tl, {char(pair + ": activity and coherence over the gait cycle (FULL dataset, 10 equalized cycles per leg; legs, surfaces and participants averaged)"), ...
        'shaded: phase of interest | TO: toe-off | cHS: contralateral heel strike (medians)'}, 'FontSize', 11);
    exportgraphics(f, fullfile(outDir, "ACTIVITY_PROFILES_" + pair + ".png"), 'Resolution', 130); close(f);
end
diary off

function y = part_mean(Pk, fld)
% mean over participants of the mean over each participant's legs x surfaces
    s = string({Pk.subject}); u = unique(s); y = zeros(numel(u), numel(Pk(1).(fld)));
    for i = 1:numel(u), y(i, :) = mean(cat(1, Pk(s == u(i)).(fld)), 1, 'omitnan'); end
    y = mean(y, 1, 'omitnan');
end

function shade_poi(ax, W, row)
    yl = [0 1]; if row == 3, yl = [0.05 0.35]; end
    if W.start_pct <= W.end_pct, segs = [W.start_pct W.end_pct]; else, segs = [W.start_pct 100; 0 W.end_pct]; end
    for k = 1:size(segs, 1)
        patch(ax, segs(k, [1 2 2 1]), yl([1 1 2 2]), [0.5 0.5 0.5], 'FaceAlpha', 0.10, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    end
end

function [r0, lagMs, pk] = xc(x1, x2, fs)
% normalised cross-correlation within +-20 ms: zero-lag value, lag and signed value of the largest |peak|
    m = round(0.020 * fs);
    [r, lags] = xcorr(x1 - mean(x1), x2 - mean(x2), m, 'coeff');
    r0 = r(lags == 0); [~, i] = max(abs(r)); lagMs = 1000 * lags(i) / fs; pk = r(i);
end
