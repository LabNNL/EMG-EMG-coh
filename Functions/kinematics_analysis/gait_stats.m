function gait_stats()
% GAIT_STATS  Do the surfaces change gait (and at which ages), and does
% walking speed explain the coherence effects?
%
% Reads   mat_gait_data/bands_<set>/GAIT_TABLES.mat           (gait_participant_tables)
%         mat_stats_data/bands_<set>/COHERENCE_STATS_...mat   (stage h: T_subj)
%         Results/bands_<set>/h_.../tables/CONTINUOUS_AGE_LME_TABLE.csv   (the primary models)
% Writes  Results/bands_<set>/gait_parameters/
%           GAIT_LME_CONTINUOUS_AGE.csv           param ~ AgeYears_z * condition + (1|subject), all cycles
%           GAIT_LME_CATEGORICAL_AGE.csv          param ~ age_group * condition + (1|subject), all cycles
%           GAIT_POSTHOC.csv                      model-based contrasts with 95% CI and Cohen's d
%           GAIT_LME_CONTINUOUS_AGE_COHERENCE_CYCLES.csv   the continuous model per pair x band dataset
%           GAIT_LME_CATEGORICAL_AGE_COHERENCE_CYCLES.csv  the age-group model per pair x band dataset
%           GAIT_POSTHOC_COHERENCE_CYCLES.csv     its post hoc contrasts (FDR within each dataset and family)
%           COHERENCE_SPEED_SENSITIVITY.csv       primary coherence models with and without speed
%           AGE_SPEED_COLLINEARITY.csv            age vs speed correlations and VIFs
%         mat_gait_data/bands_<set>/GAIT_STATS.mat   (also the fixed effects of the continuous
%           models, CONT_FIT for all cycles and FIT_B per dataset, for the age lines of gait_figures)
% Settings  C.gait.stats, and C.h_stats.lme (same fitting as the coherence models)
%
% Gait p-values are BH-FDR adjusted across parameters for each term, and
% within each post hoc family. Foot clearance (Flat only, one value per
% participant) is fitted with an ordinary linear model.

    C = config_emg();
    G = C.gait;
    HC = C.h_stats;
    S = load(fullfile(C.paths.mat_dir, 'mat_gait_data', C.paths.band_set_tag, 'GAIT_TABLES.mat'));
    % two FDR families: the main parameters, and the supplementary ones
    families = {"main", G.stats.parameters; "supplementary", G.stats.supplementary_parameters};

    [TA, sdAge, muAge] = prep_table(S.GAIT_ALL, C);
    CONT = table(); CAT = table(); POSTHOC = table(); CONT_FIT = [];
    for f = 1:size(families, 1)
        [R, fit] = continuous_models(TA, families{f,2}, HC, sdAge, G);
        CONT = [CONT; add_family(R, families{f,1})]; %#ok<AGROW>
        CONT_FIT = [CONT_FIT, fit]; %#ok<AGROW>
        [R, PH] = categorical_models(TA, families{f,2}, HC, G);
        CAT = [CAT; add_family(R, families{f,1})]; %#ok<AGROW>
        POSTHOC = [POSTHOC; add_family(PH, families{f,1})]; %#ok<AGROW>
    end

    % the same models on the cycles kept for each coherence dataset (pair x band):
    % does the manipulation check hold on the reduced data?
    CONT_B = table(); CAT_B = table(); POSTHOC_B = table();
    FIT_B = struct('pair_name', {}, 'band', {}, 'CONT_FIT', {}, 'muAge', {}, 'sdAge', {});
    U = unique(S.GAIT_COH(:, {'pair_name','band'}), 'rows');
    for k = 1:height(U)
        pb = U(k, :);
        sel = S.GAIT_COH.pair_name == pb.pair_name & S.GAIT_COH.band == pb.band;
        [TB, sdB, muB] = prep_table(S.GAIT_COH(sel, :), C);
        R = table(); Rc = table(); PHc = table(); fitB = [];
        for f = 1:size(families, 1)
            [Rf, fitf] = continuous_models(TB, families{f,2}, HC, sdB, G);
            R = [R; add_family(Rf, families{f,1})]; %#ok<AGROW>
            fitB = [fitB, fitf]; %#ok<AGROW>
            [Rcf, PHf] = categorical_models(TB, families{f,2}, HC, G);
            Rc = [Rc; add_family(Rcf, families{f,1})]; %#ok<AGROW>
            PHc = [PHc; add_family(PHf, families{f,1})]; %#ok<AGROW>
        end
        CONT_B = [CONT_B; add_dataset(R, pb)]; %#ok<AGROW>
        CAT_B = [CAT_B; add_dataset(Rc, pb)]; %#ok<AGROW>
        POSTHOC_B = [POSTHOC_B; add_dataset(PHc, pb)]; %#ok<AGROW>
        FIT_B(end+1) = struct('pair_name', pb.pair_name, 'band', pb.band, 'CONT_FIT', fitB, ...
            'muAge', muB, 'sdAge', sdB); %#ok<AGROW>
    end

    [SENS, VIF] = coherence_speed_sensitivity(G, HC, S.GAIT_COH);
    COLL = [age_speed_correlations(S.GAIT_ALL, S.GAIT_COH, G); VIF];

    out = G.io.out_dir;
    writetable(CONT, fullfile(out, 'GAIT_LME_CONTINUOUS_AGE.csv'));
    writetable(CAT, fullfile(out, 'GAIT_LME_CATEGORICAL_AGE.csv'));
    writetable(POSTHOC, fullfile(out, 'GAIT_POSTHOC.csv'));
    writetable(CONT_B, fullfile(out, 'GAIT_LME_CONTINUOUS_AGE_COHERENCE_CYCLES.csv'));
    writetable(CAT_B, fullfile(out, 'GAIT_LME_CATEGORICAL_AGE_COHERENCE_CYCLES.csv'));
    writetable(POSTHOC_B, fullfile(out, 'GAIT_POSTHOC_COHERENCE_CYCLES.csv'));
    writetable(SENS, fullfile(out, 'COHERENCE_SPEED_SENSITIVITY.csv'));
    writetable(COLL, fullfile(out, 'AGE_SPEED_COLLINEARITY.csv'));
    save(fullfile(C.paths.mat_dir, 'mat_gait_data', C.paths.band_set_tag, 'GAIT_STATS.mat'), ...
        'CONT', 'CAT', 'POSTHOC', 'CONT_B', 'CAT_B', 'POSTHOC_B', 'SENS', 'COLL', 'CONT_FIT', 'sdAge', 'muAge', 'FIT_B');

    fprintf('\nGait, continuous age (p FDR across parameters):\n');
    disp(unstack(CONT(:, {'parameter_family','parameter','term','p_fdr'}), 'p_fdr', 'term', 'VariableNamingRule', 'preserve'));
    fprintf('Coherence with and without speed (dimensionless):\n');
    disp(SENS(SENS.speed_measure == "speed_dimless" & SENS.term == "AgeYears_z", ...
        {'pair_name','metric','version','estimate','ci_low','ci_high','p','p_holm'}));
end

% ---------------------------------------------------------------------------

function T = add_family(T, family)
% The parameter family (main / supplementary; one FDR family each) as the first column.
    T = addvars(T, repmat(string(family), height(T), 1), 'Before', 1, 'NewVariableNames', 'parameter_family');
end

function T = add_dataset(T, pb)
% The coherence dataset (pair, band) as the first two columns.
    T = addvars(T, repmat(pb.pair_name, height(T), 1), repmat(pb.band, height(T), 1), ...
        'Before', 1, 'NewVariableNames', {'pair_name','band'});
end

function [T, sdAge, mu] = prep_table(T, C)
% Factors in plotting order; age z-scored over one row per participant.
    T.subject = categorical(T.subject);
    T.condition = categorical(T.condition, cellstr(C.plotting.condition_order));
    T.age_group = categorical(T.age_group, cellstr(C.plotting.age_order));
    [~, iu] = unique(T.subject);
    mu = mean(T.age_years(iu)); sdAge = std(T.age_years(iu));
    T.AgeYears_z = (T.age_years - mu) ./ sdAge;
end

function [R, FIT] = continuous_models(T, params, HC, sdAge, G)
% FIT keeps each model's fixed effects (names, estimates, covariance, DF) so
% the figures can draw the age line without refitting.
    rows = {};
    FIT = struct('parameter', {}, 'names', {}, 'beta', {}, 'cov', {}, 'dfe', {});
    for p = params
        if p == "mfc_m"
            Tm = T(ismember(string(T.condition), G.params.mfc_conditions) & isfinite(T.(p)), :);
            terms = "AgeYears_z";
            mdl = fitlm(Tm, char(p + " ~ AgeYears_z"));
        else
            Tm = T(isfinite(T.(p)), :);
            terms = ["AgeYears_z", "condition", "AgeYears_z:condition"];
            mdl = fit_h_lme(Tm, char(p + " ~ AgeYears_z * condition + (1|subject)"), HC);
        end
        sdY = std(Tm.(p));
        FIT(end+1) = struct('parameter', p, 'names', string(mdl.CoefficientNames), ...
            'beta', mdl.Coefficients.Estimate, 'cov', mdl.CoefficientCovariance, 'dfe', mdl.DFE); %#ok<AGROW>
        for term = terms
            st = term_stats(mdl, HC, term);
            rows(end+1, :) = {p, term, height(Tm), numel(unique(Tm.subject)), st.F, st.df1, st.df2, st.p, ...
                st.estimate / sdAge * 10, st.ci_low / sdAge * 10, st.ci_high / sdAge * 10, st.estimate / sdY}; %#ok<AGROW>
        end
    end
    R = cell2table(rows, 'VariableNames', {'parameter','term','n_rows','n_subjects','F','df1','df2','p', ...
        'slope_per_10y','ci_low_per_10y','ci_high_per_10y','beta_std'});
    R = add_fdr(R, 'term');
end

function [R, PH] = categorical_models(T, params, HC, G)
    rows = {};
    PH = table();
    for p = params
        if p == "mfc_m"
            Tm = T(ismember(string(T.condition), G.params.mfc_conditions) & isfinite(T.(p)), :);
            Tm.age_group = removecats(Tm.age_group);
            terms = "age_group";
            mdl = fitlm(Tm, char(p + " ~ age_group"), 'DummyVarCoding', 'effects');
        else
            Tm = T(isfinite(T.(p)), :);
            Tm.age_group = removecats(Tm.age_group);
            terms = ["age_group", "condition", "age_group:condition"];
            mdl = fit_h_lme(Tm, char(p + " ~ age_group * condition + (1|subject)"), HC);
        end
        for term = terms
            st = term_stats(mdl, HC, term);
            rows(end+1, :) = {p, term, height(Tm), numel(unique(Tm.subject)), st.F, st.df1, st.df2, st.p}; %#ok<AGROW>
        end
        PH = [PH; posthoc_contrasts(mdl, Tm, p, HC)]; %#ok<AGROW>
    end
    R = cell2table(rows, 'VariableNames', {'parameter','term','n_rows','n_subjects','F','df1','df2','p'});
    R = add_fdr(R, 'term');
    PH = add_fdr(PH, {'parameter','family'});
end

function st = term_stats(mdl, HC, term)
% F test and single-coefficient estimate, for a mixed model or a linear model.
    if isa(mdl, 'LinearMixedModel')
        st = get_lme_term_stats(mdl, HC, term);
        return;
    end
    A = anova(mdl);
    k = find(string(A.Properties.RowNames) == term, 1);
    st = struct('F', A.F(k), 'df1', A.DF(k), 'df2', mdl.DFE, 'p', A.pValue(k), ...
        'estimate', NaN, 'ci_low', NaN, 'ci_high', NaN);
    j = find(string(mdl.CoefficientNames) == term, 1);
    if ~isempty(j)
        ci = coefCI(mdl);
        st.estimate = mdl.Coefficients.Estimate(j);
        st.ci_low = ci(j, 1); st.ci_high = ci(j, 2);
    end
end

function PH = posthoc_contrasts(mdl, Tm, p, HC)
% Differences of model-estimated cell means: condition pairs over all ages and
% within each age group; age-group pairs over all surfaces and within each
% surface.
% Cohen's d = difference / sqrt(subject variance + residual variance).
    ages = categories(Tm.age_group);
    conds = categories(removecats(Tm.condition));
    has = @(a, c) any(Tm.age_group == a & Tm.condition == c);
    if isa(mdl, 'LinearMixedModel')
        % within a cell every row of the fixed-effects design is the same
        X = designMatrix(mdl, 'Fixed');
        cellRow = @(a, c) X(find(Tm.age_group == a & Tm.condition == c, 1), :);
        [psi, mse] = covarianceParameters(mdl);
        sdTot = sqrt(psi{1} + mse);
    else
        % one condition only (foot clearance): cell-means model, one coefficient per age group
        mdl = fitlm(Tm, char(p + " ~ age_group - 1"), 'DummyVarCoding', 'full');
        names = string(mdl.CoefficientNames);
        assert(numel(names) == numel(ages), 'Cell-means model of %s has %d coefficients', p, numel(names));
        cellRow = @(a, c) double(names == "age_group_" + string(a));
        sdTot = sqrt(mdl.MSE);
    end

    rows = {};
    add = @(fam, lvl, a, b, L) contrast_row(mdl, HC, L, sdTot, p, fam, lvl, a, b);
    cp = zeros(0, 2);
    if numel(conds) > 1, cp = nchoosek(1:numel(conds), 2); end
    for k = 1:size(cp, 1)
        c1 = conds{cp(k,1)}; c2 = conds{cp(k,2)};
        aa = ages(cellfun(@(a) has(a, c1) && has(a, c2), ages));
        L = mean(cell2mat(cellfun(@(a) cellRow(a, c1) - cellRow(a, c2), aa, 'UniformOutput', false)), 1);
        rows{end+1, 1} = add("condition_all_ages", "all", c1, c2, L); %#ok<AGROW>
        for ia = 1:numel(aa)
            rows{end+1, 1} = add("condition_within_age", aa{ia}, c1, c2, cellRow(aa{ia}, c1) - cellRow(aa{ia}, c2)); %#ok<AGROW>
        end
    end
    ap = nchoosek(1:numel(ages), 2);
    for k = 1:size(ap, 1)
        a1 = ages{ap(k,1)}; a2 = ages{ap(k,2)};
        cc = conds(cellfun(@(c) has(a1, c) && has(a2, c), conds));
        if isempty(cc), continue; end
        L = mean(cell2mat(cellfun(@(c) cellRow(a1, c) - cellRow(a2, c), cc, 'UniformOutput', false)), 1);
        rows{end+1, 1} = add("age_all_conditions", "all", a1, a2, L); %#ok<AGROW>
    end
    for ic = 1:numel(conds)
        for k = 1:size(ap, 1)
            a1 = ages{ap(k,1)}; a2 = ages{ap(k,2)};
            if has(a1, conds{ic}) && has(a2, conds{ic})
                rows{end+1, 1} = add("age_within_condition", conds{ic}, a1, a2, ...
                    cellRow(a1, conds{ic}) - cellRow(a2, conds{ic})); %#ok<AGROW>
            end
        end
    end
    PH = vertcat(rows{:});
end

function T = contrast_row(mdl, HC, L, sdTot, p, family, level, a, b)
    beta = mdl.Coefficients.Estimate;
    est = L * beta;
    se = sqrt(L * mdl.CoefficientCovariance * L');
    if isa(mdl, 'LinearMixedModel')
        [pv, ~, ~, df2] = coefTest(mdl, L, 0, 'DFMethod', HC.lme.df_method);
    else
        pv = coefTest(mdl, L); df2 = mdl.DFE;
    end
    tc = tinv(0.975, df2);
    T = table(string(p), string(family), string(level), string(a), string(b), est, est - tc*se, est + tc*se, ...
        df2, pv, est / sdTot, 'VariableNames', {'parameter','family','level','level_1','level_2', ...
        'difference','ci_low','ci_high','df','p','cohens_d'});
end

function T = add_fdr(T, groupVars)
% BH-FDR within each group of rows.
    T.p_fdr = nan(height(T), 1);
    g = findgroups(T(:, cellstr(groupVars)));
    for k = unique(g)'
        idx = find(g == k);
        s = apply_pairwise_p_correction(struct('p', num2cell(T.p(idx))), 'fdr');
        T.p_fdr(idx) = [s.p]';
    end
end

function [R, VIF] = coherence_speed_sensitivity(G, HC, GAIT_COH)
% The primary coherence models refitted (1) as published, (2) on the rows
% that have a speed value, (3) adding speed split into a between-participant
% part (participant mean, z-scored over participants) and a within part
% (condition deviation from that mean, divided by its SD). Holm across the
% models of the band set, per term and version, as in the primary analysis.
    W = load(G.io.h_workspace_mat, 'T_subj');
    TS = W.T_subj;
    TS.key = string(TS.subject) + "|" + string(TS.condition);
    PT = readtable(G.io.primary_table, 'TextType', 'string');
    R = table();
    VIF = table();
    for sm = G.stats.speed_covariates
        for r = 1:height(PT)
            pair = PT.pair_name(r); dv = PT.metric(r); formula = PT.model_formula(r);
            band = infer_band_from_metric_name(dv);
            Tm = TS(string(TS.pair_name) == pair & isfinite(TS.(dv)) & isfinite(TS.AgeYears_z), :);

            Sp = GAIT_COH(GAIT_COH.pair_name == pair & GAIT_COH.band == band, :);
            Sp.key = Sp.subject + "|" + Sp.condition;
            [ok, loc] = ismember(Tm.key, Sp.key);
            Tm.speed = nan(height(Tm), 1);
            Tm.speed(ok) = Sp.(sm)(loc(ok));
            Tmm = Tm(isfinite(Tm.speed), :);
            [Tmm.speed_between_z, Tmm.speed_within_z] = split_between_within(Tmm.subject, Tmm.speed);

            fAdj = regexprep(formula, '\+\s*\(1\s*\|\s*subject\)', '+ speed_between_z + speed_within_z + (1|subject)');
            M = {"original", fit_h_lme(Tm, char(formula), HC), Tm;
                 "original_same_rows", fit_h_lme(Tmm, char(formula), HC), Tmm;
                 "speed_adjusted", fit_h_lme(Tmm, char(fAdj), HC), Tmm};
            assert(abs(term_stats(M{1,2}, HC, "AgeYears_z").estimate - PT.est_age_per_sd(r)) < 1e-10, ...
                'Refit of %s %s does not reproduce the primary table', pair, dv);
            for iv = 1:size(M, 1)
                terms = ["AgeYears_z", "condition", "AgeYears_z:condition"];
                if M{iv,1} == "speed_adjusted", terms = [terms, "speed_between_z", "speed_within_z"]; end %#ok<AGROW>
                for term = terms
                    st = term_stats(M{iv,2}, HC, term);
                    R = [R; table(sm, pair, dv, M{iv,1}, string(fAdj), height(M{iv,3}), numel(unique(M{iv,3}.subject)), ...
                        term, st.estimate, st.ci_low, st.ci_high, st.F, st.df1, st.df2, st.p, ...
                        'VariableNames', {'speed_measure','pair_name','metric','version','adjusted_formula','n_rows','n_subjects', ...
                        'term','estimate','ci_low','ci_high','F','df1','df2','p'})]; %#ok<AGROW>
                end
            end
            X = designMatrix(M{3,2}, 'Fixed');
            names = string(M{3,2}.CoefficientNames);
            keep = names ~= "(Intercept)";
            v = diag(inv(corrcoef(X(:, keep))));
            VIF = [VIF; table(repmat("VIF", nnz(keep), 1), repmat(sm, nnz(keep), 1), repmat(pair + " " + dv, nnz(keep), 1), ...
                names(keep)', v, nan(nnz(keep), 1), 'VariableNames', {'measure','speed_measure','dataset','term','value','p'})]; %#ok<AGROW>
        end
    end
    R.p_holm = nan(height(R), 1);
    g = findgroups(R(:, {'speed_measure','version','term'}));
    for k = unique(g)'
        idx = find(g == k);
        s = apply_pairwise_p_correction(struct('p', num2cell(R.p(idx))), 'holm');
        R.p_holm(idx) = [s.p]';
    end
    % change of the age slope relative to the same rows without speed
    R.age_change_pct = nan(height(R), 1);
    isAdj = R.version == "speed_adjusted" & R.term == "AgeYears_z";
    for i = find(isAdj)'
        j = find(R.version == "original_same_rows" & R.term == "AgeYears_z" & R.speed_measure == R.speed_measure(i) & ...
            R.pair_name == R.pair_name(i) & R.metric == R.metric(i), 1);
        R.age_change_pct(i) = 100 * (R.estimate(i) - R.estimate(j)) / abs(R.estimate(j));
    end
end

function [b, w] = split_between_within(subject, x)
    [g, ~] = findgroups(subject);
    m = splitapply(@mean, x, g);
    [~, iu] = unique(g);
    b = (m(g) - mean(m(g(iu)))) ./ std(m(g(iu)));
    d = x - m(g);
    w = d ./ std(d);
end

function T = age_speed_correlations(GAIT_ALL, GAIT_COH, G)
% Participant level: age vs the participant's mean speed over conditions.
    rows = {};
    sets = {"all_cycles", GAIT_ALL};
    U = unique(GAIT_COH(:, {'pair_name','band'}), 'rows');
    for k = 1:height(U)
        pb = U(k, :);
        sets(end+1, :) = {pb.pair_name + " " + pb.band, GAIT_COH(GAIT_COH.pair_name == pb.pair_name & GAIT_COH.band == pb.band, :)}; %#ok<AGROW>
    end
    for k = 1:size(sets, 1)
        D = sets{k, 2};
        [g, subj] = findgroups(D.subject); %#ok<ASGLU>
        age = splitapply(@(x) x(1), D.age_years, g);
        for sm = G.stats.speed_covariates
            v = splitapply(@(x) mean(x, 'omitnan'), D.(sm), g);
            ok = isfinite(v) & isfinite(age);
            [rp, pp] = corr(age(ok), v(ok), 'Type', 'Pearson');
            [rs, ps] = corr(age(ok), v(ok), 'Type', 'Spearman');
            rows(end+1, :) = {"pearson_r", sm, sets{k,1}, "age_years", rp, pp}; %#ok<AGROW>
            rows(end+1, :) = {"spearman_rho", sm, sets{k,1}, "age_years", rs, ps}; %#ok<AGROW>
        end
    end
    T = cell2table(rows, 'VariableNames', {'measure','speed_measure','dataset','term','value','p'});
end
