function G = compute_coactive_poi_gating(P, Tseg, analysis_cycle_mask, equalized_cycle_mask, pairName, C, W)
% COMPUTE_COACTIVE_POI_GATING  Which POI instants the coherence metrics average
% over (W.poi_gating, set from C.analysis.coherence_metric).
%
% mode "poi"      : G.mask_all = G.mask_eq = [] (no gating: the whole POI).
% mode "coactive" : for the cycles of each mask (all analysis cycles; the
%   equalized subset), the burst probability of each muscle at each of the
%   W.n_interp_time points of the normalised cycle is the fraction of those
%   cycles in which the muscle is in a burst there. Bursts are the stage c
%   bursts stored by stage f (P.muscle1_bursts_idx / muscle2_bursts_idx, in
%   original-signal samples); each cycle is sampled at
%   round(linspace(cycle start, cycle end, n_interp_time)). An instant is
%   co-active when both probabilities are >= threshold and it lies in the POI.
%   A mask with fewer than min_points co-active instants is all false, so
%   the metrics computed with it are NaN.
% The same rule is checked in Tools/crosstalk_controls/cc4_active_only_auc.m.

    nT = W.n_interp_time;
    G = struct('mode', "poi", 'threshold', NaN, 'min_points', NaN, 'mask_all', [], 'mask_eq', [], ...
        'n_active_all', NaN, 'n_active_eq', NaN, 'p1_all', [], 'p2_all', [], 'p1_eq', [], 'p2_eq', []);
    if ~isfield(W, 'poi_gating') || string(W.poi_gating.mode) ~= "coactive"
        return;
    end
    G.mode = "coactive";
    G.threshold = W.poi_gating.threshold;
    G.min_points = W.poi_gating.min_points;

    poiMeta = get_pair_poi_metadata(pairName, C, nT);
    poi = false(1, nT);
    poi(poiMeta.indices) = true;

    n = numel(P.original_signal_1);
    b1 = runs_to_mask(P.muscle1_bursts_idx, n);
    b2 = runs_to_mask(P.muscle2_bursts_idx, n);

    [G.p1_all, G.p2_all] = burst_probability(b1, b2, Tseg, analysis_cycle_mask, nT);
    G.mask_all = gate(poi, G.p1_all, G.p2_all, G.threshold, G.min_points);
    G.n_active_all = sum(poi & G.p1_all >= G.threshold & G.p2_all >= G.threshold);

    if ~isempty(equalized_cycle_mask) && any(equalized_cycle_mask)
        [G.p1_eq, G.p2_eq] = burst_probability(b1, b2, Tseg, equalized_cycle_mask, nT);
        G.mask_eq = gate(poi, G.p1_eq, G.p2_eq, G.threshold, G.min_points);
        G.n_active_eq = sum(poi & G.p1_eq >= G.threshold & G.p2_eq >= G.threshold);
    else
        G.mask_eq = false(1, nT);
        G.n_active_eq = 0;
    end
end

function m = runs_to_mask(runs, n)
    m = false(n, 1);
    for k = 1:size(runs, 1)
        m(max(1, runs(k, 1)):min(n, runs(k, 2))) = true;
    end
end

function [p1, p2] = burst_probability(b1, b2, Tseg, cycleMask, nT)
    idx = find(cycleMask(:)');
    p1 = zeros(1, nT); p2 = zeros(1, nT);
    for r = idx
        ii = round(linspace(Tseg.original_cycle_start_idx(r), Tseg.original_cycle_end_idx(r), nT));
        p1 = p1 + b1(ii)'; p2 = p2 + b2(ii)';
    end
    p1 = p1 / numel(idx); p2 = p2 / numel(idx);
end

function m = gate(poi, p1, p2, th, minPts)
    m = poi & p1 >= th & p2 >= th;
    if sum(m) < minPts
        m(:) = false;
    end
end
