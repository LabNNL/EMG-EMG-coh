% CC6_COACTIVE_INSTANTS_FIGURE  Methods figure (read-only): how the co-active
% instants of the main metric are defined, and how they differ from the common
% window of the along-cycle SPM.
%
% Per pair (columns: TAprox-TAdist, SOL-GM), real data:
%   A, B  two example signals (youngest and oldest participant on Flat): the
%         bursts of each muscle in the 10 cycles used for coherence, then the
%         burst probability of each muscle (fraction of those cycles in a
%         burst) and the co-active instants of THAT signal (both >= 0.5,
%         inside the POI);
%   C     the co-active instants of every signal, sorted by age: each signal
%         has its own instants, there is no window common to everyone;
%   D     the share of signals whose metric includes each instant, and the
%         common window (>= 50 % of signals) used ONLY by the along-cycle SPM.
% The burst probabilities are recomputed from the stage f bursts and checked
% against those stored by stage g (R.POI.gating).
%
% Reads   stage g co-active results (COHERENCE_RESULTS_<BAND>.mat) and the
%         stage f band file (FINAL_PAIRED_SIGNALS_<BAND>.mat)
% Writes  Results/crosstalk_controls/cc6_coactive_instants/CC6_COACTIVE_INSTANTS.png
%         Results/crosstalk_controls/cc6_coactive_instants/CC6_SUMMARY.csv

here = fileparts(mfilename('fullpath')); root = fullfile(here, '..', '..');
run(fullfile(root, 'startup.m')); addpath(fullfile(root, 'Tools', 'validity_checks'));
C = config_emg('coherence_metric', "coactive");
St = vc_style();
band = "Gamma";                     % masks of the Gamma dataset (HighBeta: same rule, its own cycles)
pairs = ["TAprox_TAdist", "SOL_GM"];
th = C.g_coherence.params.poi_gating.threshold;
outDir = fullfile(root, 'Results', 'checks', 'crosstalk_controls', 'cc6_coactive_instants');
if ~isfolder(outDir), mkdir(outDir); end

L = load(fullfile(C.paths.coherence_dir, "COHERENCE_RESULTS_" + upper(band) + ".mat"));
S = L.COHERENCE_RESULTS;
F = load(C.f_final_signals.io.out_mat_band.(band));
FP = F.("FINAL_PAIRED_SIGNALS_" + upper(band));

%% 1. Collect every signal's co-active mask
rows = {}; M = []; P1 = []; P2 = [];
for s = string(fieldnames(S))'
    for c = string(fieldnames(S.(s)))'
        for l = string(fieldnames(S.(s).(c)))'
            for p = string(fieldnames(S.(s).(c).(l)))'
                if ~ismember(p, pairs), continue; end
                R = S.(s).(c).(l).(p);
                if ~isfield(R, 'POI') || ~isfield(R.POI, 'gating') || isempty(R.POI.gating.mask_eq) || ~any(R.POI.gating.mask_eq), continue; end
                rows(end+1, :) = {s, c, l, p}; %#ok<SAGROW>
                M(end+1, :) = R.POI.gating.mask_eq; P1(end+1, :) = R.POI.gating.p1_eq; P2(end+1, :) = R.POI.gating.p2_eq; %#ok<SAGROW>
            end
        end
    end
end
T = cell2table(rows, 'VariableNames', {'subject', 'condition', 'leg', 'pair'});
T.age = get_subject_age_years(T.subject, C);
T.group = arrayfun(@(x) subject_to_group(x, C), T.subject);
T.n_active = sum(M, 2);
M = logical(M); nT = size(M, 2); tp = linspace(0, 100, nT);
ageOrder = string(C.plotting.age_order);

%% 2. Figure
f = figure('Visible', 'off', 'Color', 'w', 'Position', [40 40 1500 1750]);
tl = tiledlayout(f, 6, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
summ = {};
for ip = 1:numel(pairs)
    pr = pairs(ip); mus = split(pr, "_");
    sel = find(T.pair == pr);
    poiMeta = get_pair_poi_metadata(pr, C, nT); poi = false(1, nT); poi(poiMeta.indices) = true;
    % examples: youngest and oldest participant on Flat
    fl = sel(T.condition(sel) == "Flat" & isfinite(T.age(sel)));
    [~, iy] = min(T.age(fl)); [~, io] = max(T.age(fl));
    ex = fl([iy io]);
    for ie = 1:2
        k = ex(ie); R = S.(T.subject(k)).(T.condition(k)).(T.leg(k)).(pr);
        P = FP.(T.subject(k)).(T.condition(k)).(T.leg(k)).(pr);
        [B1, B2] = cycle_bursts(P, R, nT);
        assert(max(abs(mean(B1, 1) - P1(k, :))) < 1e-12 && max(abs(mean(B2, 1) - P2(k, :))) < 1e-12, ...
            'Burst probabilities do not match stage g for %s', strjoin([T.subject(k) T.condition(k) T.leg(k) pr], ' '));
        gcol = St.age_cols(ageOrder == T.group(k), :);
        % raster
        ax = nexttile(tl, (2 * ie - 2) * 2 + ip); hold(ax, 'on');
        shade(ax, tp, poi, [0.4 size(B1, 1) + 0.6], St.window_rest);
        h1 = gobjects(1); h2 = gobjects(1);
        for r = 1:size(B1, 1)
            hh = runs(ax, tp, B1(r, :), r - 0.17, 0.26, St.ink); if isgraphics(hh), h1 = hh; end
            hh = runs(ax, tp, B2(r, :), r + 0.17, 0.26, [0.62 0.62 0.62]); if isgraphics(hh), h2 = hh; end
        end
        xlim(ax, [0 100]); ylim(ax, [0.4 size(B1, 1) + 0.6]); set(ax, 'YDir', 'reverse', 'XTickLabel', [], 'YTick', 1:size(B1, 1), 'XColor', St.ink, 'YColor', St.ink, 'FontSize', 8);
        ylabel(ax, 'Cycle');
        title(ax, sprintf('%s | %s, %.1f years, %s, %s leg: bursts in its %d cycles', strrep(pr, '_', '–'), ...
            display_label(T.group(k), C), T.age(k), T.condition(k), T.leg(k), size(B1, 1)), 'FontWeight', 'normal', 'Color', St.ink, 'FontSize', 9);
        if ie == 1 && isgraphics(h1) && isgraphics(h2)
            legend(ax, [h1 h2], mus, 'Location', 'northeastoutside', 'Box', 'off', 'FontSize', 8);
        end
        % probabilities and the co-active instants of this signal
        ax = nexttile(tl, (2 * ie - 1) * 2 + ip); hold(ax, 'on');
        shade(ax, tp, poi, [0 1.18], St.window_rest);
        shade(ax, tp, M(k, :), [0 1.18], gcol, 0.45);
        plot(ax, tp, P1(k, :), '-', 'Color', St.ink, 'LineWidth', 1.3, 'HandleVisibility', 'off');
        plot(ax, tp, P2(k, :), '-', 'Color', [0.62 0.62 0.62], 'LineWidth', 1.3, 'HandleVisibility', 'off');
        yline(ax, th, ':', sprintf('%d of %d cycles', round(th * size(B1, 1)), size(B1, 1)), 'Color', St.ink, 'LabelHorizontalAlignment', 'left', 'FontSize', 8);
        xlim(ax, [0 100]); ylim(ax, [0 1.18]); set(ax, 'XColor', St.ink, 'YColor', St.ink, 'FontSize', 8, 'YTick', 0:0.25:1); ax.YGrid = 'on'; ax.GridColor = St.grid;
        ylabel(ax, {'Burst', 'probability'});
        set(ax, 'XTickLabel', []);
        text(ax, 99, 1.16, sprintf('coloured: co-active instants of this signal (both \\geq 0.5, inside the POI), n = %d', T.n_active(k)), 'Color', St.ink, 'FontSize', 8, ...
            'VerticalAlignment', 'top', 'HorizontalAlignment', 'right', 'BackgroundColor', 'w', 'Margin', 1);
    end
    % C: every signal's instants, sorted by age
    [~, ord] = sort(T.age(sel)); so = sel(ord);
    img = ones(numel(so), nT, 3);
    for r = 1:numel(so)
        for ch = 1:3
            v = img(r, :, ch); v(poi) = St.window_rest(ch); v(M(so(r), :)) = St.age_cols(ageOrder == T.group(so(r)), ch); img(r, :, ch) = v;
        end
    end
    ax = nexttile(tl, 8 + ip);
    image(ax, tp, 1:numel(so), img); set(ax, 'YDir', 'normal', 'XTickLabel', [], 'XColor', St.ink, 'YColor', St.ink, 'FontSize', 8);
    g = T.group(so); edges = [find([true; g(2:end) ~= g(1:end-1)]); numel(so) + 1];
    yt = (edges(1:end-1) + edges(2:end) - 1) / 2;
    set(ax, 'YTick', yt, 'YTickLabel', display_label(g(edges(1:end-1)), C));
    hold(ax, 'on'); for e = edges(2:end-1)', yline(ax, e - 0.5, '-', 'Color', 'w', 'LineWidth', 1); end
    title(ax, sprintf('Co-active instants of every signal (%d signals, sorted by age): each signal has its own', numel(so)), 'FontWeight', 'normal', 'Color', St.ink, 'FontSize', 9);
    % D: share of signals including each instant, and the SPM common window
    share = mean(M(sel, :), 1);
    win = poi & share >= 0.5;
    ax = nexttile(tl, 10 + ip); hold(ax, 'on');
    shade(ax, tp, poi & ~win, [0 1], St.window_rest);
    shade(ax, tp, win, [0 1], St.window);
    plot(ax, tp, share, '-', 'Color', St.ink, 'LineWidth', 1.5);
    yline(ax, 0.5, ':', 'Color', St.ink);
    xlim(ax, [0 100]); ylim(ax, [0 1]); set(ax, 'XColor', St.ink, 'YColor', St.ink, 'FontSize', 8); ax.YGrid = 'on'; ax.GridColor = St.grid;
    ylabel(ax, {'Share of signals', 'including the instant'}); xlabel(ax, '% gait cycle (0 = heel strike)');
    title(ax, 'Grey: common window (≥ 50 % of signals), used only for the along-cycle SPM', 'FontWeight', 'normal', 'Color', St.ink, 'FontSize', 9);
    % summary: how much of each signal's metric lies outside the common window
    outside = arrayfun(@(r) sum(M(r, :) & ~win) / max(1, sum(M(r, :))), sel);
    missed = arrayfun(@(r) sum(win & ~M(r, :)) / max(1, sum(win)), sel);
    summ(end+1, :) = {pr, band, numel(sel), median(T.n_active(sel)), min(T.n_active(sel)), sum(win), median(outside), median(missed)}; %#ok<SAGROW>
end
% panel letters (A, B: example signals; C: all signals; D: share and common window)
let = ["A" "A" "B" "B" "C" "C" "D" "D"]; tiles = [1 2 5 6 9 10 11 12];
for q = 1:numel(tiles)
    axq = nexttile(tl, tiles(q));
    text(axq, -0.07, 1.06, let(q), 'Units', 'normalized', 'FontWeight', 'bold', 'FontSize', 13, 'Color', St.ink);
end
exportgraphics(f, fullfile(outDir, 'CC6_COACTIVE_INSTANTS.png'), 'Resolution', 170);
close(f);
SU = cell2table(summ, 'VariableNames', {'pair', 'band', 'n_signals', 'median_n_active', 'min_n_active', ...
    'n_common_window', 'median_share_of_signal_instants_outside_window', 'median_share_of_window_not_in_signal'});
writetable(SU, fullfile(outDir, 'CC6_SUMMARY.csv'));
disp(SU);

function [B1, B2] = cycle_bursts(P, R, nT)
% Bursts of each muscle at the nT points of each of the cycles used for coherence
    n = numel(P.original_signal_1);
    b1 = false(n, 1); b2 = false(n, 1);
    for k = 1:size(P.muscle1_bursts_idx, 1), b1(max(1, P.muscle1_bursts_idx(k, 1)):min(n, P.muscle1_bursts_idx(k, 2))) = true; end
    for k = 1:size(P.muscle2_bursts_idx, 1), b2(max(1, P.muscle2_bursts_idx(k, 1)):min(n, P.muscle2_bursts_idx(k, 2))) = true; end
    Tseg = P.final_cycle_segments_table;
    idx = find(R.analysis_cycle_mask_equalized(:)');
    B1 = false(numel(idx), nT); B2 = B1;
    for j = 1:numel(idx)
        ii = round(linspace(Tseg.original_cycle_start_idx(idx(j)), Tseg.original_cycle_end_idx(idx(j)), nT));
        B1(j, :) = b1(ii)'; B2(j, :) = b2(ii)';
    end
end

function h = runs(ax, tp, m, y, hgt, col)
    d = diff([false, m, false]); st = find(d == 1); en = find(d == -1) - 1; h = gobjects(1);
    for k = 1:numel(st)
        h = patch(ax, tp([st(k) en(k) en(k) st(k)]), y + hgt / 2 * [-1 -1 1 1], col, 'EdgeColor', 'none');
    end
end

function shade(ax, tp, m, yl, col, alpha)
    if nargin < 6, alpha = 1; end
    d = diff([false, m, false]); st = find(d == 1); en = find(d == -1) - 1;
    for k = 1:numel(st)
        patch(ax, tp([st(k) en(k) en(k) st(k)]), yl([1 1 2 2]), col, 'EdgeColor', 'none', 'FaceAlpha', alpha, 'HandleVisibility', 'off');
    end
end
