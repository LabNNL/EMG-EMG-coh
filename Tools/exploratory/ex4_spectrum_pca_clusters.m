% EX4_SPECTRUM_PCA_CLUSTERS  Exploratory (post hoc, read-only): do the data form
% groups of their own, instead of the pre-made age groups?
%
% 1. Participant spectra. The 20-60 Hz co-active coherence spectra are rebuilt
%    from COHERENCE_RESULTS_FULL.mat exactly as in h_spectrum_curves_and_spm
%    (spectrum source map, mean over R.POI.indices = the co-active instants,
%    freq_in_band, min cycles, legs averaged). Check: the mean of each spectrum
%    equals T_spec_subject_flat.csv (<= 1e-12), else the script stops. The
%    spectra are cached in EX4_SPECTRA_SUBJECT.mat (rebuilt when the FULL file
%    is newer).
%
% 2. Functional PCA per pair: one spectrum per participant (mean over the
%    surfaces they have), centred, not scaled. Each PC is signed so that its
%    loadings sum to > 0 (a higher score = more coherence). Reported: variance
%    explained, loadings, scores vs age (Spearman), and the per-surface
%    spectra projected on the same PCs with
%    score ~ AgeYears_z * condition + (1|subject) (fit_h_lme, Satterthwaite;
%    Holm per PC x term across the 2 pairs).
%
% 3. Clustering, on participant-level features:
%    - "TA spectrum" / "SOL-GM spectrum": the PC scores reaching var_target %
%      of the variance, all divided by the SD of PC1 (keeps the geometry of the
%      spectra);
%    - "Coherence + gait": TA HighBeta, TA Gamma, SOL-GM HighBeta, SOL-GM Gamma
%      AUC_norm and 4 gait parameters (size-free: dimensionless speed,
%      normalised stride length, step width, stride-time CV), participant
%      means over surfaces, z-scored, complete cases;
%    - "TA coherence + gait": the same without SOL-GM (more participants).
%    Every feature set is rotated to its principal axes (all kept: a rotation,
%    so distances and Ward are unchanged). A diagonal Gaussian mixture then
%    contains the full single Gaussian as k = 1, so correlated features alone
%    cannot create clusters.
%    - Gaussian mixture, k = 1..kMax, chosen by BIC (k = 1 = no clusters);
%      n_rep replicates, regularised, seeded.
%    - Ward hierarchical clustering, mean silhouette for k = 2..kMax. Its max
%      over k is tested against n_null data sets drawn from one Gaussian with
%      the same covariance (unimodal data also give silhouettes of ~0.3).
%    - The 2-cluster solutions (GMM and Ward; cluster 1 = the younger one) are
%      compared with the age groups (cross-table, adjusted Rand index) and
%      with continuous age (Kruskal-Wallis, mean age per cluster).
%
% 4. Outliers. Sections 2-3 run twice: all participants, then without
%    outliers, flagged by a rule fixed in advance: modified z-score > 3.5
%    (Iglewicz & Hoaglin 1993) of a participant's mean 20-60 Hz coherence
%    within a pair (spectrum PCA and its clusters), or of any coherence
%    feature (coherence + gait sets; gait is not screened, because high
%    stride-time variability is normal in young children, not an artefact). Unscaled PCA, BIC and silhouette are all
%    sensitive to single extreme points; the flagged rows are in EX4_OUTLIERS.csv.
%
% Reads   COHERENCE_RESULTS_FULL.mat (HC.io.coh_mat), T_spec_subject_flat.csv,
%         T_subject_after_leg_average.csv, GAIT_PARAMETERS_ALL_CYCLES.csv
% Writes  Results/exploratory/ex4_spectrum_pca_clusters/
%           EX4_SPECTRA_SUBJECT.mat      participant x surface spectra (cache)
%           EX4_REPRODUCTION_CHECK.csv
%           EX4_PCA_VARIANCE.csv, EX4_PCA_LOADINGS.csv, EX4_PC_SCORES.csv
%           EX4_PC_AGE.csv               Spearman of PC scores with age
%           EX4_PC_LMM.csv               per-surface PC scores, age x condition LMM
%           EX4_CLUSTER_SELECTION.csv    BIC and silhouette per k
%           EX4_CLUSTER_SUMMARY.csv      per feature set: chosen k, null test, ARI, Kruskal-Wallis
%           EX4_CLUSTER_CROSSTAB.csv, EX4_CLUSTER_ASSIGNMENTS.csv
%           EX4_OUTLIERS.csv
%           EX4_PCA.png, EX4_CLUSTERS.png (+ _without_outliers); every table has a variant column

here = fileparts(mfilename('fullpath')); root = fullfile(here, '..', '..');
run(fullfile(root, 'startup.m')); addpath(fullfile(root, 'Tools', 'validity_checks'));
C = config_emg();
HC = C.h_stats;
HS = HC.spectrum;
St = vc_style();
outDir = fullfile(root, 'Results', 'exploratory', 'ex4_spectrum_pca_clusters');
if ~isfolder(outDir), mkdir(outDir); end

pairs = string(HC.analysis.pairs_to_analyze);
bands = string(C.shared_wavelet.band_names);
ageOrder = string(C.plotting.age_order);
condOrder = string(C.plotting.condition_order);
var_target = 90;        % % of variance kept for clustering on spectrum PCs
nPcModel = 3;           % PCs reported against age and in the LMM
kMax = 5;
n_rep = 20;
gmmReg = 1e-3;
n_null = 500;
seed = 1;
variants = ["all", "without_outliers"];
outlier_z = 3.5;        % modified z-score cut-off (Iglewicz & Hoaglin)
gaitVars = ["speed_dimless", "stride_length_norm", "step_width_m", "cv_stride_time_pct"];
assert(strcmpi(string(HC.analysis.metric_scope), "POI"), 'ex4 rebuilds POI spectra only.');

%% 1. Participant spectra
cacheFile = fullfile(outDir, 'EX4_SPECTRA_SUBJECT.mat');
dFull = dir(HC.io.coh_mat); dCache = dir(cacheFile);
if ~isempty(dCache) && dCache.datenum > dFull.datenum
    load(cacheFile, 'SP', 'freq');
    fprintf('Spectra read from the cache (%d rows).\n', height(SP));
else
    fprintf('Loading %s ...\n', HC.io.coh_mat);
    L0 = load(HC.io.coh_mat, 'COHERENCE_RESULTS'); COH = L0.COHERENCE_RESULTS; clear L0
    rows = {}; freq = [];
    subjAll = fieldnames(COH);
    for iS = 1:numel(subjAll)
        s = subjAll{iS};
        ag = string(subject_to_group(s, C));
        if ~ismember(ag, ageOrder), continue; end
        for cond = string(fieldnames(COH.(s)))'
            if ~ismember(cond, condOrder), continue; end
            for leg = string(fieldnames(COH.(s).(cond)))'
                for p = pairs
                    R = get_nested_result(COH, s, char(cond), char(leg), char(p));
                    if isempty(R), continue; end
                    M = get_coherence_map_for_source(R, HS.spectrum_source);
                    if isempty(M) || ~isfield(R, 'Freq') || isempty(R.Freq), continue; end
                    nC = get_field_or_nan(R, 'n_cycles_used');
                    if isnan(nC) || nC < HC.analysis.min_cycles_required, continue; end
                    if ~result_has_poi(R), continue; end
                    idx = get_poi_indices(R);
                    if isempty(idx), continue; end
                    spec = mean(M(:, idx), 2, 'omitnan'); f = R.Freq(:);
                    keep = isfinite(f) & isfinite(spec); f = f(keep); spec = spec(keep);
                    keep = freq_in_band(f, HC.analysis.spectrum_freq_range); f = f(keep); spec = spec(keep);
                    if isempty(f), continue; end
                    [f, o] = sort(f, 'ascend'); spec = spec(o);
                    if isempty(freq), freq = f'; end
                    assert(numel(f) == numel(freq) && max(abs(f' - freq)) < 1e-9, 'Frequency axes differ between results.');
                    rows(end+1, :) = {string(s), ag, cond, leg, p, spec'}; %#ok<SAGROW>
                end
            end
        end
    end
    clear COH
    Trow = cell2table(rows(:, 1:5), 'VariableNames', {'subject', 'age_group', 'condition', 'leg', 'pair_name'});
    Srow = cat(1, rows{:, 6});
    [g, SP] = findgroups(Trow(:, {'subject', 'age_group', 'condition', 'pair_name'}));
    SP.n_legs = accumarray(g, 1);
    SP.Spectrum = splitapply(@(x) mean(x, 1, 'omitnan'), Srow, g);
    save(cacheFile, 'SP', 'freq');
end

Tf = readtable(fullfile(HS.tables_dir, 'T_spec_subject_flat.csv'), 'TextType', 'string');
keyS = SP.subject + "|" + SP.condition + "|" + SP.pair_name;
keyF = Tf.subject + "|" + Tf.condition + "|" + Tf.pair_name;
[tf, loc] = ismember(keyS, keyF);
dmax = max(abs(mean(SP.Spectrum, 2) - Tf.mean_spectrum_value(loc(tf))));
CHK = table(height(SP), height(Tf), sum(tf), all(SP.n_legs == Tf.n_legs_collapsed(loc(tf))), dmax, numel(freq), freq(1), freq(end), ...
    'VariableNames', {'n_rows_rebuilt', 'n_rows_stage_h', 'n_rows_matched', 'n_legs_match', 'max_abs_diff_mean_spectrum', 'n_freq_bins', 'freq_min_hz', 'freq_max_hz'});
writetable(CHK, fullfile(outDir, 'EX4_REPRODUCTION_CHECK.csv'));
disp(CHK);
assert(all(tf) && height(SP) == height(Tf) && CHK.n_legs_match && dmax <= 1e-12, 'Rebuilt spectra do not match stage h.');

T = readtable(fullfile(HC.io.tables_dir, 'T_subject_after_leg_average.csv'), 'TextType', 'string');
[subjU, ia] = unique(T.subject);
AGE = table(subjU, T.AgeYears(ia), T.AgeYears_z(ia), T.age_group(ia), 'VariableNames', {'subject', 'AgeYears', 'AgeYears_z', 'age_group'});
[hasAge, locA] = ismember(SP.subject, AGE.subject);
SP = SP(hasAge, :); locA = locA(hasAge);
SP.AgeYears = AGE.AgeYears(locA); SP.AgeYears_z = AGE.AgeYears_z(locA);
SP = SP(isfinite(SP.AgeYears), :);

%% 2-4. PCA, clustering and figures, for each variant (all participants, then without outliers)
% participant means over surfaces (coherence + gait feature sets)
P = AGE;
for p = pairs
    for b = bands
        dv = b + "_AUC_norm";
        P.(p + "_" + b) = arrayfun(@(s) mean(T.(dv)(T.subject == s & T.pair_name == p), 'omitnan'), P.subject);
    end
end
GA = readtable(fullfile(C.paths.band_results_dir, 'gait_parameters', 'GAIT_PARAMETERS_ALL_CYCLES.csv'), 'TextType', 'string');
for v = gaitVars
    P.(v) = arrayfun(@(s) mean(GA.(v)(GA.subject == s), 'omitnan'), P.subject);
end
cohAll = reshape((pairs' + "_" + bands)', 1, []);
cohTA = pairs(1) + "_" + bands;
featSets = {[cohAll, gaitVars], [cohTA, gaitVars]};
featNames = ["Coherence (4) + gait (4)", "TA coherence (2) + gait (4)"];

varRows = {}; loadRows = {}; scoreRows = {}; ageRows = {}; lmmRows = {};
selRows = {}; sumRows = {}; ctRows = {}; asgRows = {}; outRows = {};
opts = statset('MaxIter', 1000);
for variant = variants
    dropOut = variant == "without_outliers";

    % ---------- 2. Functional PCA per pair ----------
    PCA = struct();
    for p = pairs
        Sp = SP(SP.pair_name == p, :);
        [g, subjP] = findgroups(Sp.subject);
        X = splitapply(@(x) mean(x, 1), Sp.Spectrum, g);
        nSurf = accumarray(g, 1);
        [~, ia] = unique(g); ageP = Sp.AgeYears(ia); grpP = Sp.age_group(ia);
        if dropOut
            z = modified_z(mean(X, 2)); out = abs(z) > outlier_z;
            for i = find(out)'
                outRows(end+1, :) = {pair_label(p) + " spectrum", subjP(i), grpP(i), ageP(i), "mean coherence 20-60 Hz", mean(X(i, :)), z(i), nSurf(i)}; %#ok<SAGROW>
            end
            Sp = Sp(~ismember(Sp.subject, subjP(out)), :);
            X = X(~out, :); nSurf = nSurf(~out); subjP = subjP(~out); ageP = ageP(~out); grpP = grpP(~out);
        end
        mu = mean(X, 1);
        [coeff, score, latent, ~, expl] = pca(X);
        sgn = sign(sum(coeff, 1)); sgn(sgn == 0) = 1;
        coeff = coeff .* sgn; score = score .* sgn;
        nK90 = find(cumsum(expl) >= var_target, 1);
        PCA.(char(p)) = struct('mu', mu, 'coeff', coeff, 'score', score, 'latent', latent, 'expl', expl, ...
            'nK90', nK90, 'subject', subjP, 'age', ageP, 'group', grpP);

        for k = 1:min(numel(expl), 8)
            varRows(end+1, :) = {variant, p, k, expl(k), sum(expl(1:k)), size(X, 1), numel(freq)}; %#ok<SAGROW>
        end
        for k = 1:nPcModel
            for j = 1:numel(freq)
                loadRows(end+1, :) = {variant, p, k, freq(j), coeff(j, k), mu(j)}; %#ok<SAGROW>
            end
            [r, pv] = corr(score(:, k), ageP, 'Type', 'Spearman');
            rLev = corr(score(:, k), mean(X, 2));
            ageRows(end+1, :) = {variant, p, k, expl(k), size(X, 1), r, pv, rLev}; %#ok<SAGROW>
        end
        for i = 1:numel(subjP)
            scoreRows(end+1, :) = [{variant, p, subjP(i), grpP(i), ageP(i), nSurf(i), mean(X(i, :))}, num2cell(score(i, 1:5))]; %#ok<SAGROW>
        end

        % per-surface spectra projected on the participant PCs
        Zs = (Sp.Spectrum - mu) * coeff(:, 1:nPcModel);
        Tm = table(categorical(Sp.subject), categorical(Sp.condition, condOrder, condOrder, 'Ordinal', true), Sp.AgeYears_z, ...
            'VariableNames', {'subject', 'condition', 'AgeYears_z'});
        Tm.condition = removecats(Tm.condition);
        for k = 1:nPcModel
            Tm.score = Zs(:, k);
            lme = fit_h_lme(Tm, 'score ~ AgeYears_z * condition + (1|subject)', HC);
            for term = ["AgeYears_z", "condition", "AgeYears_z:condition"]
                s = get_lme_term_stats(lme, HC, term);
                lmmRows(end+1, :) = {variant, p, k, term, height(Tm), numel(unique(Tm.subject)), s.F, s.df1, s.df2, s.p, s.estimate, s.ci_low, s.ci_high}; %#ok<SAGROW>
            end
        end
    end

    % ---------- 3. Clustering ----------
    FS = struct('name', {}, 'subject', {}, 'X', {}, 'age', {}, 'group', {}, 'axis_label', {});
    for p = pairs
        Q = PCA.(char(p));
        FS(end+1) = struct('name', pair_label(p) + " spectrum (" + Q.nK90 + " PCs)", 'subject', Q.subject, ...
            'X', Q.score(:, 1:Q.nK90) / std(Q.score(:, 1)), 'age', Q.age, 'group', Q.group, 'axis_label', "spectrum PC"); %#ok<SAGROW>
    end
    for iv = 1:numel(featSets)
        fv = featSets{iv};
        ok = all(isfinite(P{:, fv}), 2) & isfinite(P.AgeYears);
        if dropOut
            fc = fv(~ismember(fv, gaitVars));      % coherence features only: high gait variability is normal in young children
            Zm = modified_z(P{ok, fc});
            idxOk = find(ok);
            for i = find(any(abs(Zm) > outlier_z, 2))'
                for j = find(abs(Zm(i, :)) > outlier_z)
                    outRows(end+1, :) = {featNames(iv), P.subject(idxOk(i)), P.age_group(idxOk(i)), P.AgeYears(idxOk(i)), fc(j), P{idxOk(i), fc(j)}, Zm(i, j), NaN}; %#ok<SAGROW>
                end
                ok(idxOk(i)) = false;
            end
        end
        [~, Xr] = pca(normalize(P{ok, fv}));     % rotation to principal axes, all kept
        FS(end+1) = struct('name', featNames(iv), 'subject', P.subject(ok), 'X', Xr, 'age', P.AgeYears(ok), ...
            'group', P.age_group(ok), 'axis_label', "feature PC"); %#ok<SAGROW>
    end

    CL = struct('bic', {}, 'sil', {}, 'silNull95', {}, 'cl2', {});
    for iF = 1:numel(FS)
        X = FS(iF).X; n = size(X, 1); d = size(X, 2);
        rng(seed);
        bic = nan(1, kMax); gms = cell(1, kMax);
        for k = 1:kMax
            try
                gms{k} = fitgmdist(X, k, 'CovarianceType', 'diagonal', 'RegularizationValue', gmmReg, 'Replicates', n_rep, 'Options', opts);
                bic(k) = gms{k}.BIC;
            catch
            end
        end
        [~, kBest] = min(bic);
        Zl = linkage(X, 'ward');
        sil = nan(1, kMax); clW = cell(1, kMax);
        for k = 2:kMax
            clW{k} = cluster(Zl, 'maxclust', k);
            sil(k) = mean(silhouette(X, clW{k}));
        end
        [silMax, kSil] = max(sil);
        % null: one Gaussian with the same covariance
        Cx = cov(X); silNull = nan(n_null, 1);
        for r = 1:n_null
            Xn = mvnrnd(zeros(1, d), Cx, n);
            Zn = linkage(Xn, 'ward');
            sn = nan(1, kMax);
            for k = 2:kMax, sn(k) = mean(silhouette(Xn, cluster(Zn, 'maxclust', k))); end
            silNull(r) = max(sn);
        end
        pSil = (1 + sum(silNull >= silMax)) / (1 + n_null);

        % 2-cluster solutions (and the BIC choice), cluster 1 = the younger one
        parts = struct('method', {"GMM k=2", "Ward k=2"}, 'cl', {cluster(gms{2}, X), clW{2}});
        if kBest > 2, parts(end+1) = struct('method', "GMM k=" + kBest + " (BIC)", 'cl', cluster(gms{kBest}, X)); end %#ok<SAGROW>
        for ip = 1:numel(parts)
            cl = parts(ip).cl;
            [~, ord] = sort(accumarray(cl, FS(iF).age, [], @mean));
            rk = zeros(1, numel(ord)); rk(ord) = 1:numel(ord); cl = rk(cl)';
            parts(ip).cl = cl;
            nk = accumarray(cl, 1)'; mAge = accumarray(cl, FS(iF).age, [], @mean)';
            pKW = kruskalwallis(FS(iF).age, cl, 'off');
            sumRows(end+1, :) = {variant, FS(iF).name, n, d, kBest, bic(1) - min(bic(2:end)), silMax, kSil, prctile(silNull, 95), pSil, ...
                parts(ip).method, strjoin(string(nk), "/"), strjoin(compose("%.1f", mAge), "/"), adjusted_rand(cl, FS(iF).group), pKW}; %#ok<SAGROW>
            for c = 1:max(cl)
                ctRows(end+1, :) = [{variant, FS(iF).name, parts(ip).method, c}, num2cell(arrayfun(@(gname) sum(cl == c & FS(iF).group == gname), ageOrder))]; %#ok<SAGROW>
            end
            for i = 1:n
                asgRows(end+1, :) = {variant, FS(iF).name, parts(ip).method, FS(iF).subject(i), FS(iF).group(i), FS(iF).age(i), cl(i)}; %#ok<SAGROW>
            end
        end
        for k = 1:kMax
            selRows(end+1, :) = {variant, FS(iF).name, n, d, k, bic(k), bic(k) - bic(1), sil(k)}; %#ok<SAGROW>
        end
        CL(iF) = struct('bic', bic, 'sil', sil, 'silNull95', prctile(silNull, 95), 'cl2', parts(1).cl);
    end

    % ---------- 4. Figures ----------
    sfx = ""; if dropOut, sfx = "_" + variant; end
    fs = 8;
    fmt = @(ax) set(ax, 'FontSize', fs, 'TickDir', 'out', 'Box', 'off', 'GridColor', St.grid, 'XGrid', 'on', 'YGrid', 'on');
    ttl = @(ax, s) title(ax, s, 'FontSize', fs, 'FontWeight', 'normal', 'Interpreter', 'none');
    f = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 24 11]);
    tl = tiledlayout(f, numel(pairs), 4, 'TileSpacing', 'compact', 'Padding', 'compact');
    for p = pairs
        Q = PCA.(char(p));
        A = cell2table(ageRows, 'VariableNames', {'variant', 'pair_name', 'pc', 'e', 'n', 'r', 'p', 'l'});
        A = A(A.variant == variant, :);
        for k = 1:2
            ax = nexttile(tl); hold(ax, 'on');
            dlt = 2 * sqrt(Q.latent(k)) * Q.coeff(:, k)';
            plot(ax, freq, Q.mu, '-', 'Color', St.ink, 'LineWidth', 1.2);
            plot(ax, freq, Q.mu + dlt, '-', 'Color', St.cond_cols(3, :), 'LineWidth', 1);
            plot(ax, freq, Q.mu - dlt, '--', 'Color', St.cond_cols(1, :), 'LineWidth', 1);
            fmt(ax); xlim(ax, freq([1 end]));
            xlabel(ax, 'Frequency (Hz)', 'FontSize', fs); ylabel(ax, 'Coherence', 'FontSize', fs);
            ttl(ax, sprintf('%s | PC%d (%.0f%% of variance)', pair_label(p), k, Q.expl(k)));
            if p == pairs(1) && k == 1, legend(ax, {'mean', '+2 SD of PC', '-2 SD of PC'}, 'Box', 'off', 'FontSize', 7, 'Location', 'best'); end
        end
        for k = 1:2
            ax = nexttile(tl); hold(ax, 'on');
            for ig = 1:numel(ageOrder)
                m = Q.group == ageOrder(ig);
                scatter(ax, Q.age(m), Q.score(m, k), 20, St.age_cols(ig, :), 'filled', St.age_markers{ig}, 'MarkerEdgeColor', St.ink);
            end
            yline(ax, 0, ':', 'Color', St.ink); fmt(ax);
            r = A(A.pair_name == p & A.pc == k, :);
            xlabel(ax, 'Age (years)', 'FontSize', fs); ylabel(ax, sprintf('PC%d score', k), 'FontSize', fs);
            ttl(ax, sprintf('Spearman %.2f, p = %.2g (n = %d)', r.r, r.p, r.n));
            if p == pairs(1) && k == 1, legend(ax, cellstr(display_label(ageOrder, C)), 'Box', 'off', 'FontSize', 7, 'Location', 'best'); end
        end
    end
    exportgraphics(f, fullfile(outDir, "EX4_PCA" + sfx + ".png"), 'Resolution', 200);
    close(f);

    f = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 24 5.8 * numel(FS)]);
    tl = tiledlayout(f, numel(FS), 4, 'TileSpacing', 'compact', 'Padding', 'compact');
    for iF = 1:numel(FS)
        X = FS(iF).X; cl = CL(iF).cl2;
        Sx = sumRows(strcmp(cellfun(@char, sumRows(:, 1), 'UniformOutput', false), char(variant)) & ...
            strcmp(cellfun(@char, sumRows(:, 2), 'UniformOutput', false), char(FS(iF).name)) & ...
            strcmp(cellfun(@char, sumRows(:, 11), 'UniformOutput', false), 'GMM k=2'), :);
        ax = nexttile(tl); hold(ax, 'on');
        plot(ax, 1:kMax, CL(iF).bic - CL(iF).bic(1), '-o', 'Color', St.ink, 'MarkerFaceColor', St.ink, 'MarkerSize', 4);
        [~, kb] = min(CL(iF).bic); plot(ax, kb, CL(iF).bic(kb) - CL(iF).bic(1), 'o', 'Color', St.cond_cols(3, :), 'MarkerSize', 8, 'LineWidth', 1.2);
        yline(ax, 0, ':', 'Color', St.ink); fmt(ax); xticks(ax, 1:kMax);
        xlabel(ax, 'k (Gaussian mixture)', 'FontSize', fs); ylabel(ax, 'BIC - BIC(k = 1)', 'FontSize', fs);
        ttl(ax, {char(FS(iF).name), sprintf('n = %d; lowest BIC at k = %d', size(X, 1), kb)});
        ax = nexttile(tl); hold(ax, 'on');
        plot(ax, 2:kMax, CL(iF).sil(2:end), '-o', 'Color', St.ink, 'MarkerFaceColor', St.ink, 'MarkerSize', 4);
        yline(ax, CL(iF).silNull95, '--', 'Color', St.cond_cols(2, :));
        fmt(ax); xticks(ax, 2:kMax); ylim(ax, [0 max(0.6, max(CL(iF).sil) + 0.05)]);
        xlabel(ax, 'k (Ward)', 'FontSize', fs); ylabel(ax, 'Mean silhouette', 'FontSize', fs);
        ttl(ax, {'Ward silhouette', sprintf('dashed: one-Gaussian 95th pct; p = %.3f', Sx{10})});
        ax = nexttile(tl); hold(ax, 'on');
        for ig = 1:numel(ageOrder)
            for c = 1:2
                m = FS(iF).group == ageOrder(ig) & cl == c;
                if c == 1
                    scatter(ax, X(m, 1), X(m, 2), 20, St.age_cols(ig, :), 'filled', St.age_markers{ig}, 'MarkerEdgeColor', St.ink);
                else
                    scatter(ax, X(m, 1), X(m, 2), 20, St.age_cols(ig, :), St.age_markers{ig}, 'LineWidth', 1.2);
                end
            end
        end
        fmt(ax);
        xlabel(ax, FS(iF).axis_label + " 1", 'FontSize', fs); ylabel(ax, FS(iF).axis_label + " 2", 'FontSize', fs);
        ttl(ax, {'colour: age group', 'filled / open: GMM k = 2 cluster 1 / 2'});
        ax = nexttile(tl); hold(ax, 'on');
        for c = 1:2
            swarmchart(ax, c * ones(sum(cl == c), 1), FS(iF).age(cl == c), 14, St.age_cols(2 * c, :), 'filled', 'MarkerEdgeColor', St.ink, 'XJitterWidth', 0.5);
        end
        fmt(ax); xlim(ax, [0.4 2.6]); xticks(ax, 1:2); xticklabels(ax, {'cluster 1', 'cluster 2'});
        ylabel(ax, 'Age (years)', 'FontSize', fs);
        ttl(ax, {sprintf('GMM k = 2 (sizes %s)', Sx{12}), sprintf('ARI vs age groups %.2f; Kruskal p = %.2g', Sx{14}, Sx{15})});
    end
    exportgraphics(f, fullfile(outDir, "EX4_CLUSTERS" + sfx + ".png"), 'Resolution', 200);
    close(f);
end

%% 5. Tables
VAR = cell2table(varRows, 'VariableNames', {'variant', 'pair_name', 'pc', 'variance_explained_pct', 'cumulative_pct', 'n_participants', 'n_freq_bins'});
LOAD = cell2table(loadRows, 'VariableNames', {'variant', 'pair_name', 'pc', 'freq_hz', 'loading', 'mean_spectrum'});
PCAGE = cell2table(ageRows, 'VariableNames', {'variant', 'pair_name', 'pc', 'variance_explained_pct', 'n_participants', 'spearman_vs_age', 'p_vs_age', 'pearson_vs_mean_level'});
SCORES = cell2table(scoreRows, 'VariableNames', {'variant', 'pair_name', 'subject', 'age_group', 'AgeYears', 'n_surfaces', 'mean_coherence_20_60', 'PC1', 'PC2', 'PC3', 'PC4', 'PC5'});
LMM = cell2table(lmmRows, 'VariableNames', {'variant', 'pair_name', 'pc', 'term', 'n_rows', 'n_subjects', 'F', 'df1', 'df2', 'p', 'estimate', 'ci_low', 'ci_high'});
LMM.p_holm = nan(height(LMM), 1);
G = findgroups(LMM.variant, LMM.pc, LMM.term);
for g = unique(G)'
    m = G == g;
    s = apply_pairwise_p_correction(struct('p', num2cell(LMM.p(m))), 'holm');
    LMM.p_holm(m) = [s.p]';
end
LMM.holm_family = repmat("this variant, PC and term across the 2 pairs", height(LMM), 1);
SEL = cell2table(selRows, 'VariableNames', {'variant', 'feature_set', 'n', 'n_dims', 'k', 'gmm_bic', 'gmm_bic_minus_k1', 'ward_mean_silhouette'});
SUM = cell2table(sumRows, 'VariableNames', {'variant', 'feature_set', 'n', 'n_dims', 'gmm_best_k_bic', 'bic_k1_minus_best_k_gt1', ...
    'ward_max_silhouette', 'ward_k_at_max', 'null_silhouette_95pct', 'p_silhouette_vs_gaussian', ...
    'partition', 'cluster_sizes', 'cluster_mean_age', 'adjusted_rand_vs_age_group', 'p_kruskal_age'});
CT = cell2table(ctRows, 'VariableNames', [{'variant', 'feature_set', 'partition', 'cluster'}, cellstr(ageOrder)]);
ASG = cell2table(asgRows, 'VariableNames', {'variant', 'feature_set', 'partition', 'subject', 'age_group', 'AgeYears', 'cluster'});
OUTL = cell2table(outRows, 'VariableNames', {'set', 'subject', 'age_group', 'AgeYears', 'feature', 'value', 'modified_z', 'n_surfaces'});
writetable(VAR, fullfile(outDir, 'EX4_PCA_VARIANCE.csv'));
writetable(LOAD, fullfile(outDir, 'EX4_PCA_LOADINGS.csv'));
writetable(PCAGE, fullfile(outDir, 'EX4_PC_AGE.csv'));
writetable(SCORES, fullfile(outDir, 'EX4_PC_SCORES.csv'));
writetable(LMM, fullfile(outDir, 'EX4_PC_LMM.csv'));
writetable(SEL, fullfile(outDir, 'EX4_CLUSTER_SELECTION.csv'));
writetable(SUM, fullfile(outDir, 'EX4_CLUSTER_SUMMARY.csv'));
writetable(CT, fullfile(outDir, 'EX4_CLUSTER_CROSSTAB.csv'));
writetable(ASG, fullfile(outDir, 'EX4_CLUSTER_ASSIGNMENTS.csv'));
writetable(OUTL, fullfile(outDir, 'EX4_OUTLIERS.csv'));
disp(OUTL);
disp(VAR(VAR.pc <= 3, :)); disp(PCAGE);
disp(LMM(:, {'variant', 'pair_name', 'pc', 'term', 'F', 'p', 'p_holm', 'estimate'}));
disp(SUM(:, {'variant', 'feature_set', 'n', 'gmm_best_k_bic', 'bic_k1_minus_best_k_gt1', 'ward_max_silhouette', 'ward_k_at_max', ...
    'p_silhouette_vs_gaussian', 'partition', 'cluster_sizes', 'cluster_mean_age', 'adjusted_rand_vs_age_group', 'p_kruskal_age'}));
fprintf('ex4 done: %s\n', outDir);

function s = pair_label(p)
    s = strrep(string(p), "_", "–");
end

function z = modified_z(X)
% Modified z-score per column (Iglewicz & Hoaglin 1993): 0.6745 (x - median) / MAD.
    med = median(X, 1, 'omitnan');
    mad1 = median(abs(X - med), 1, 'omitnan');
    z = 0.6745 * (X - med) ./ mad1;
end

function a = adjusted_rand(x, y)
% Adjusted Rand index between two partitions (Hubert & Arabie 1985).
    [~, ~, gx] = unique(x); [~, ~, gy] = unique(y);
    N = accumarray([gx(:) gy(:)], 1);
    c2 = @(v) sum(v(:) .* (v(:) - 1) / 2);
    s = c2(N); a1 = c2(sum(N, 2)); b1 = c2(sum(N, 1));
    e = a1 * b1 / c2(sum(N(:)));
    a = (s - e) / ((a1 + b1) / 2 - e);
end
