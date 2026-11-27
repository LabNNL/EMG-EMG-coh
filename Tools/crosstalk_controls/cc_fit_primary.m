function T = cc_fit_primary(L, C, dvSuffix, label, covSuffix)
% CC_FIT_PRIMARY  The stage h primary model on per-leg values of any metric.
%
%   T = cc_fit_primary(L, C, dvSuffix, label)
%   T = cc_fit_primary(L, C, dvSuffix, label, covSuffix)
%
% L has one row per leg: subject, age_group, condition, leg, pair_name and,
% per band, a column <Band>_<dvSuffix> (and <Band>_<covSuffix> for a
% covariate). Legs are averaged within subject x age group x condition x pair
% as in h_build_tables (same categoricals), AgeYears_z is taken from the
% stage h subject table, and per pair and band
%   DV ~ AgeYears_z * condition [+ cov_z] + (1|subject)
% is fitted with fit_h_lme / get_lme_term_stats (C.h_stats.lme: effects
% coding, REML, Satterthwaite). The covariate is z-scored within each model.
% p-values are Holm-adjusted per term across all models of this call.

    if nargin < 5, covSuffix = ""; end
    HC = C.h_stats;
    TS = readtable(fullfile(HC.io.tables_dir, 'T_subject_after_leg_average.csv'), 'TextType', 'string');
    [~, ia] = unique(TS.subject);
    ageZ = containers.Map(cellstr(TS.subject(ia)), num2cell(TS.AgeYears_z(ia)));
    sdYears = std(TS.AgeYears(ia), 'omitnan');

    bands = reshape(string(C.shared_wavelet.band_names), 1, []);
    pairsAll = unique(string(L.pair_name), 'stable');
    pairOrder = [reshape(string(HC.analysis.pairs_to_analyze), 1, []), setdiff(pairsAll', string(HC.analysis.pairs_to_analyze), 'stable')];
    pairOrder = pairOrder(ismember(pairOrder, pairsAll));

    K = table();
    K.subject   = categorical(string(L.subject));
    K.age_group = categorical(string(L.age_group), C.plotting.age_order, C.plotting.age_order, 'Ordinal', true);
    K.condition = categorical(string(L.condition), C.plotting.condition_order, C.plotting.condition_order, 'Ordinal', true);
    K.pair_name = categorical(string(L.pair_name), pairOrder, pairOrder, 'Ordinal', true);
    G = findgroups(K);
    S = unique(K, 'rows');
    S.AgeYears_z = cellfun(@(s) ageZ(s), cellstr(S.subject));
    vars = bands + "_" + dvSuffix;
    if strlength(covSuffix) > 0, vars = [vars, bands + "_" + covSuffix]; end
    for v = vars
        S.(v) = splitapply(@(x) mean(x, 'omitnan'), L.(v), G);
    end

    rows = {};
    for p = pairOrder
        Tp = S(S.pair_name == p, :);
        Tp.condition = removecats(Tp.condition); Tp.subject = removecats(Tp.subject);
        for b = bands
            dv = char(b + "_" + dvSuffix);
            ok = ~isnan(Tp.(dv)) & ~isnan(Tp.AgeYears_z);
            covTerm = "";
            if strlength(covSuffix) > 0
                cv = char(b + "_" + covSuffix);
                ok = ok & ~isnan(Tp.(cv));
            end
            Tm = Tp(ok, :);
            if height(Tm) < 10, continue; end
            if strlength(covSuffix) > 0
                Tm.cov_z = (Tm.(cv) - mean(Tm.(cv))) ./ std(Tm.(cv));
                covTerm = " + cov_z";
            end
            formula = sprintf('%s ~ AgeYears_z * condition%s + (1|subject)', dv, covTerm);
            lme = fit_h_lme(Tm, formula, HC);
            sA = get_lme_term_stats(lme, HC, 'AgeYears_z');
            sC = get_lme_term_stats(lme, HC, 'condition');
            sI = get_lme_term_stats(lme, HC, 'AgeYears_z:condition');
            sV = struct('p', NaN, 'estimate', NaN);
            if strlength(covSuffix) > 0, sV = get_lme_term_stats(lme, HC, 'cov_z'); end
            rows(end+1, :) = {string(label), p, string(dv), string(formula), height(Tm), numel(unique(Tm.subject)), ...
                mean(Tm.(dv)), sA.estimate, sA.ci_low, sA.ci_high, sA.estimate / sdYears, sA.p, sC.p, sI.p, sV.estimate, sV.p}; %#ok<AGROW>
        end
    end
    T = cell2table(rows, 'VariableNames', {'model_set', 'pair_name', 'metric', 'formula', 'n_rows', 'n_subjects', 'mean_dv', ...
        'est_age_per_sd', 'ci_low_age_per_sd', 'ci_high_age_per_sd', 'est_age_per_year', 'p_age', 'p_condition', ...
        'p_age_condition', 'est_cov_per_sd', 'p_cov'});
    for pv = ["p_age", "p_condition", "p_age_condition", "p_cov"]
        if all(isnan(T.(pv))), T.(pv + "_holm") = T.(pv); continue; end
        s = apply_pairwise_p_correction(struct('p', num2cell(T.(pv))), 'holm');
        T.(pv + "_holm") = [s.p]';
    end
end
