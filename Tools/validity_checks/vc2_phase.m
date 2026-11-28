% VC2_PHASE  Validity check 2 (read-only): phase cancellation in the pooled
% coherence (h_pooled_coherence).
%
% The pooled estimate |sum_i Sxy_i|^2 / (sum Sxx_i * sum Syy_i) sums complex
% POI cross-spectra; the individual statistics average |Sxy(t,f)|^2/(Sxx Syy)
% over the POI. Between the two, phase can cancel at three levels:
%   (1) over time within the POI   (Sxy averaged over POI time points first),
%   (2) between the two legs        (legs averaged as complex spectra),
%   (3) between participants        (the pooled sum).
% For every age group x surface x pair x band this script reports each level,
% and for level 3 brackets the pooled value between
%   random phase  : same participants' |Sxy_i|, each rotated by a random phase
%   aligned phase : (sum_i |Sxy_i|)^2 / (sum Sxx * sum Syy), no cancellation
% PCI = (pooled - random) / (aligned - random), 0 = no phase consistency
% beyond chance, 1 = identical phase in every participant.
%
% Reads   mat_stats_data/bands_<set>/pooled_coherence/POOLED_COHERENCE.mat
%         mat_coherence_data/bands_<set>/COHERENCE_RESULTS_FULL.mat (per-leg POI metrics)
%         <h tables>/T_subject_after_leg_average.csv (the statistics' metric)
% Writes  Results/validity_checks/vc2_phase/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'validity_checks', 'vc2_phase');
if ~isfolder(outDir), mkdir(outDir); end
diary(fullfile(outDir, 'vc2.log')); diary on
rs = RandStream('twister', 'Seed', 1);
nRand = 1000; nDer = 200;

L = load(fullfile(C.h_stats.io.mat_dir, 'pooled_coherence', 'POOLED_COHERENCE.mat'), 'PART', 'POOL', 'Freq');
PART = L.PART; POOL = L.POOL; Freq = L.Freq(:);
TS = readtable(fullfile(C.h_stats.io.tables_dir, 'T_subject_after_leg_average.csv'), 'TextType', 'string');
fprintf('Loading COHERENCE_RESULTS_FULL ...\n');
K = load(fullfile(C.paths.coherence_dir, 'COHERENCE_RESULTS_FULL.mat'), 'COHERENCE_RESULTS'); CR = K.COHERENCE_RESULTS; clear K

FB = C.shared_wavelet.FreqBands; bandNames = string(fieldnames(FB))';
ages = string(C.plotting.age_order); conds = string(C.plotting.condition_order);
pairs = string(C.h_stats.analysis.pairs_to_analyze);
grp = arrayfun(@(p) string(C.groups(char(p.subject))), PART)';

%% per participant: levels 1 and 2
nP = numel(PART); nF = numel(Freq);
legCoh = nan(nF, nP); legFloor = nan(nF, nP); legPhaseCons = nan(nF, nP);
statsFull = nan(nP, numel(bandNames));
for i = 1:nP
    E = PART(i); c = zeros(nF, 1); fl = zeros(nF, 1); S = complex(zeros(nF, numel(E.legs)));
    for l = 1:numel(E.legs)
        M = E.legs(l).Mxy; n = size(M, 1);
        Sxy = zeros(nF, 1); for k = 1:n, Sxy = Sxy + squeeze(M(k, k, :)); end; Sxy = Sxy / n;
        Sxx = mean(E.legs(l).Pxx, 2); Syy = mean(E.legs(l).Pyy, 2);
        S(:, l) = Sxy;
        c = c + abs(Sxy).^2 ./ (Sxx .* Syy);
        f0 = zeros(nF, 1);
        for r = 1:nDer
            d = derangement(n, rs); Sd = zeros(nF, 1);
            for k = 1:n, Sd = Sd + squeeze(M(k, d(k), :)); end
            f0 = f0 + abs(Sd / n).^2 ./ (Sxx .* Syy);
        end
        fl = fl + f0 / nDer;
    end
    legCoh(:, i) = c / numel(E.legs); legFloor(:, i) = fl / numel(E.legs);
    assert(max(abs(mean(S, 2) - E.Sxy_poi) ./ abs(E.Sxy_poi)) < 1e-9, 'leg Sxy does not average to PART.Sxy_poi');
    if numel(E.legs) == 2, legPhaseCons(:, i) = abs(sum(S, 2)) ./ sum(abs(S), 2); end
    % stage g's own POI metric on the FULL dataset (the cycles pooled here), legs averaged
    v = nan(0, numel(bandNames));
    for leg = ["left", "right"]
        if isfield(CR.(E.subject).(E.condition), leg) && isfield(CR.(E.subject).(E.condition).(leg), E.pair_name)
            Q = CR.(E.subject).(E.condition).(leg).(E.pair_name);
            if isfield(Q, 'analysis_cycle_mask_equalized') && any(Q.analysis_cycle_mask_equalized)
                v(end+1, :) = arrayfun(@(b) Q.Metrics.equalized.poi.auc_norm.(b), bandNames); %#ok<AGROW>
            end
        end
    end
    statsFull(i, :) = mean(v, 1, 'omitnan');
end
clear CR

%% per pool: level 3, and the comparison table
rows = {}; PH = struct([]);
for p = pairs
    for c = conds
        for a = ages
            sel = find(string({PART.pair_name})' == p & string({PART.condition})' == c & grp == a);
            if isempty(sel), continue; end
            Sxy = [PART(sel).Sxy_poi]; Sxx = [PART(sel).Sxx_poi]; Syy = [PART(sel).Syy_poi];
            den = sum(Sxx, 2) .* sum(Syy, 2);
            pooled = abs(sum(Sxy, 2)).^2 ./ den;
            Pk = POOL(string({POOL.pair_name}) == p & string({POOL.condition}) == c & string({POOL.age_group}) == a);
            assert(max(abs(pooled - Pk.coh_poi)) < 1e-10, 'pooled coherence does not reproduce POOL');
            aligned = sum(abs(Sxy), 2).^2 ./ den;
            rnd = zeros(nF, nRand);
            for r = 1:nRand
                rnd(:, r) = abs(sum(abs(Sxy) .* exp(1i * 2 * pi * rand(rs, 1, numel(sel))), 2)).^2 ./ den;
            end
            rndMean = mean(rnd, 2); rnd95 = prctile(rnd, 95, 2);
            ray = abs(mean(exp(1i * angle(Sxy)), 2));
            PH(end+1).pair = p; PH(end).cond = c; PH(end).age = a; %#ok<SAGROW>
            PH(end).phase = angle(Sxy); PH(end).w = abs(Sxy) ./ sqrt(Sxx .* Syy); PH(end).pooled_phase = angle(sum(Sxy, 2));
            PH(end).subjects = string({PART(sel).subject});
            for ib = 1:numel(bandNames)
                b = bandNames(ib); m = Freq >= FB.(b)(1) & Freq <= FB.(b)(2);
                ts = TS(TS.pair_name == p & TS.condition == c & ismember(TS.subject, string({PART(sel).subject})), :);
                bm = @(x) mean(mean(x(m, :), 1), 2, 'omitnan');
                rows(end+1, :) = {p, c, a, b, numel(sel), ...
                    mean(ts.(b + "_AUC_norm"), 'omitnan'), ...                 % statistics' metric (band dataset)
                    mean(statsFull(sel, ib), 'omitnan'), ...                    % same metric, FULL cycles
                    bm(legCoh(:, sel)), bm(legFloor(:, sel)), ...               % level 1: POI spectrum per leg, floor
                    bm([PART(sel).coh_poi]), ...                                % level 2: legs complex-averaged
                    bm(pooled), bm(rndMean), bm(rnd95), bm(aligned), ...        % level 3
                    bm(ray), mean(legPhaseCons(m, sel), 'all', 'omitnan'), ...
                    (bm(pooled) - bm(rndMean)) / (bm(aligned) - bm(rndMean))}; %#ok<SAGROW>
            end
        end
    end
end
T = cell2table(rows, 'VariableNames', {'pair_name','condition','age_group','band','n_participants', ...
    'stats_auc_norm_band_dataset','stats_auc_norm_full_dataset','leg_poispec_coh','leg_poispec_floor', ...
    'participant_poispec_coh_legs_complex','pooled','pooled_random_phase_mean','pooled_random_phase_95', ...
    'pooled_aligned_phase','rayleigh_R_unweighted','leg_phase_consistency','PCI'});
T.stats_minus_floor_1_over_N = T.stats_auc_norm_full_dataset - 0.1;
T.leg_poispec_minus_floor = T.leg_poispec_coh - T.leg_poispec_floor;
T.pooled_over_aligned = T.pooled ./ T.pooled_aligned_phase;
writetable(T, fullfile(outDir, 'PHASE_DECOMPOSITION.csv'));
fmt = T(:, {'pair_name','condition','age_group','band','n_participants','stats_auc_norm_band_dataset', ...
    'stats_minus_floor_1_over_N','leg_poispec_minus_floor','participant_poispec_coh_legs_complex','pooled', ...
    'pooled_random_phase_mean','pooled_aligned_phase','PCI','leg_phase_consistency'});
disp(fmt);

%% does the age ordering of the pooled coherence follow strength or consistency?
R = {};
for p = pairs
    for b = bandNames
        for c = conds
            t = T(T.pair_name == p & T.band == b & T.condition == c, :);
            [~, iP] = max(t.pooled); [~, iS] = max(t.stats_minus_floor_1_over_N); [~, iL] = max(t.leg_poispec_minus_floor);
            [~, iA] = max(t.pooled_aligned_phase); [~, iC] = max(t.PCI);
            R(end+1, :) = {p, b, c, t.age_group(iP), t.age_group(iS), t.age_group(iL), t.age_group(iA), t.age_group(iC), ...
                corr(t.pooled, t.stats_minus_floor_1_over_N, 'Type', 'Spearman'), corr(t.pooled, t.PCI, 'Type', 'Spearman'), ...
                corr(t.pooled, t.pooled_aligned_phase, 'Type', 'Spearman')}; %#ok<SAGROW>
        end
    end
end
RK = cell2table(R, 'VariableNames', {'pair_name','band','condition','top_pooled','top_stats_metric','top_leg_poispec', ...
    'top_aligned','top_PCI','rho_pooled_vs_stats','rho_pooled_vs_PCI','rho_pooled_vs_aligned'});
disp(RK); writetable(RK, fullfile(outDir, 'AGE_ORDERING.csv'));

%% per-participant phase: circular mean per band and its spread within each group
P2 = {};
for k = 1:numel(PH)
    for b = bandNames
        m = Freq >= FB.(b)(1) & Freq <= FB.(b)(2);
        z = sum(PH(k).w(m, :) .* exp(1i * PH(k).phase(m, :)), 1);   % coherence-weighted, per participant
        th = angle(z);
        P2(end+1, :) = {PH(k).pair, PH(k).cond, PH(k).age, b, numel(th), rad2deg(angle(mean(exp(1i * th)))), ...
            abs(mean(exp(1i * th))), rad2deg(median(abs(th))), mean(abs(th) < pi / 4)}; %#ok<SAGROW>
    end
end
PP = cell2table(P2, 'VariableNames', {'pair_name','condition','age_group','band','n','group_mean_phase_deg', ...
    'R_band_phase','median_abs_phase_deg','frac_within_45deg_of_0'});
disp(PP); writetable(PP, fullfile(outDir, 'PARTICIPANT_BAND_PHASE.csv'));

%% figures
ST = vc_style();
fs = sort(Freq);
for p = pairs
    f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1300 1150]);
    tl = tiledlayout(f, numel(ages), numel(conds), 'TileSpacing', 'compact', 'Padding', 'compact');
    for ia = 1:numel(ages)
        for c = conds
            ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on'); ax.GridColor = ST.grid;
            k = find([PH.pair] == p & [PH.cond] == c & [PH.age] == ages(ia));
            if isempty(k), axis(ax, 'off'); continue; end
            [~, o] = sort(Freq);
            for j = 1:size(PH(k).phase, 2)
                y = rad2deg(PH(k).phase(o, j)); y([false; abs(diff(y)) > 180]) = NaN;   % break at wraps
                al = min(1, max(0.12, 3 * mean(PH(k).w(:, j))));
                plot(ax, fs, y, '-', 'Color', [ST.age_cols(ia, :) al], 'LineWidth', 1);
            end
            y = rad2deg(PH(k).pooled_phase(o)); y([false; abs(diff(y)) > 180]) = NaN;
            plot(ax, fs, y, 'k-', 'LineWidth', 2.2);
            yline(ax, 0, ':', 'Color', ST.ink); xline(ax, 30.5, ':', 'Color', ST.ink);
            ylim(ax, [-180 180]); yticks(ax, -180:90:180); xlim(ax, [20 60]);
            t = T(T.pair_name == p & T.condition == c & T.age_group == ages(ia), :);
            title(ax, sprintf('%s | %s (n=%d)', ages(ia), c, t.n_participants(1)), 'FontWeight', 'normal');
            subtitle(ax, sprintf('PCI HighBeta %.2f | Gamma %.2f', t.PCI(t.band == "HighBeta"), t.PCI(t.band == "Gamma")), 'Color', ST.ink);
            if c == conds(1), ylabel(ax, 'phase of S_{xy} (deg)'); end
            if ia == numel(ages), xlabel(ax, 'Hz'); end
        end
    end
    title(tl, {char(p + " - POI cross-spectrum phase per participant (legs averaged); black = phase of the pooled sum"), ...
        'line opacity ~ that participant''s POI coherence; phase > 0: signal 1 leads'}, 'FontSize', 11);
    exportgraphics(f, fullfile(outDir, "PHASE_SPECTRA_" + p + ".png"), 'Resolution', 130); close(f);
end

f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1400 800]);
tl = tiledlayout(f, numel(pairs), 2 * numel(bandNames), 'TileSpacing', 'compact', 'Padding', 'compact');
cmk = {'o', 's', '^'};
for p = pairs
    for b = bandNames
        ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on'); ax.GridColor = ST.grid;
        for ic = 1:numel(conds)
            t = T(T.pair_name == p & T.band == b & T.condition == conds(ic), :);
            x = (1:numel(ages)) + 0.12 * (ic - 2);
            [~, o] = ismember(ages, t.age_group);
            plot(ax, x, t.pooled(o), ['-' cmk{ic}], 'Color', ST.ink, 'MarkerFaceColor', ST.ink, 'MarkerSize', 6, 'LineWidth', 1.2);
            plot(ax, x, t.pooled_random_phase_95(o), cmk{ic}, 'Color', ST.ink, 'MarkerSize', 6);
        end
        xticks(ax, 1:numel(ages)); xticklabels(ax, ages); xlim(ax, [0.5 numel(ages) + 0.5]);
        title(ax, p + " " + b + ": pooled", 'Interpreter', 'none', 'FontWeight', 'normal');
        subtitle(ax, 'filled: pooled | open: 95% random-phase', 'Color', ST.ink);
        if b == bandNames(1), ylabel(ax, 'coherence'); end
        ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on'); ax.GridColor = ST.grid;
        for ic = 1:numel(conds)
            t = T(T.pair_name == p & T.band == b & T.condition == conds(ic), :);
            x = (1:numel(ages)) + 0.12 * (ic - 2);
            [~, o] = ismember(ages, t.age_group);
            plot(ax, x, t.stats_minus_floor_1_over_N(o), ['-' cmk{ic}], 'Color', ST.ink, 'MarkerFaceColor', ST.ink, 'MarkerSize', 6, 'LineWidth', 1.2);
        end
        yline(ax, 0, ':', 'Color', ST.ink);
        xticks(ax, 1:numel(ages)); xticklabels(ax, ages); xlim(ax, [0.5 numel(ages) + 0.5]);
        title(ax, p + " " + b + ": mean individual", 'Interpreter', 'none', 'FontWeight', 'normal');
        subtitle(ax, 'statistics'' POI metric minus 1/N floor', 'Color', ST.ink);
    end
end
lg = legend(ax, conds, 'Orientation', 'horizontal'); lg.Layout.Tile = 'south';
exportgraphics(f, fullfile(outDir, 'POOLED_VS_INDIVIDUAL.png'), 'Resolution', 130); close(f);
diary off

function d = derangement(n, rs)
    while true
        d = randperm(rs, n);
        if all(d ~= 1:n), return; end
    end
end
