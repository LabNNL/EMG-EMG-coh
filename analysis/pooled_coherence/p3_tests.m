function p3_tests(bandSet)
% P3_TESTS  Amjad et al. (1997) chi-squared tests on the POI coherence,
% frequency by frequency (steps 3 and 4).
%
% z = atanh(|R|), |R| = sqrt(coherence), Var(z) ~ 1/(2L). As in NeuroSpec
% (pool_scf.m / pool_scf_out.m, column 8): chi2 = 2*(sum L_i z_i^2 - (sum L_i z_i)^2 / sum L_i).
%   Difference test (step 3): two pooled estimates (two age groups, same surface
%     and pair), chi2 = (z1 - z2)^2 / (1/(2 L1) + 1/(2 L2)), 1 DOF, 5% at 3.84.
%   Homogeneity test (step 4): the participants of one group x surface x pair,
%     z_i from each participant's own (leg-averaged) coherence, L_i its cycles,
%     k - 1 DOF.
%
% Reads   mat_data/mat_pooled_coherence/bands_<set>/POOLED.mat, PARTICIPANT_SPECTRA.mat
% Writes  analysis/pooled_coherence/out/bands_<set>/DIFFERENCE_TESTS.csv,
%         DIFFERENCE_TESTS_BANDS.csv, HOMOGENEITY.csv

    C = config_emg(bandSet);
    matDir = fullfile(C.paths.mat_dir, 'mat_pooled_coherence', C.paths.band_set_tag);
    outDir = fullfile(fileparts(mfilename('fullpath')), 'out', C.paths.band_set_tag);
    P = load(fullfile(matDir, 'POOLED.mat')); POOL = P.POOL; Freq = P.Freq;
    S = load(fullfile(matDir, 'PARTICIPANT_SPECTRA.mat')); PART = S.PART;
    ages = string(C.plotting.age_order);
    bands = [8 12; 13 20; 20 30; 31 60];
    bands = bands(bands(:, 2) > min(Freq) + 0.5 & bands(:, 1) < max(Freq) - 0.5, :);   % at least partly inside the set's range
    z = @(coh) atanh(sqrt(coh));

    % ---- step 3: difference between age groups
    rows = {}; brows = {};
    ap = nchoosek(1:numel(ages), 2);
    for p = unique(string({POOL.pair_name}), 'stable')
        for c = unique(string({POOL.condition}), 'stable')
            for k = 1:size(ap, 1)
                A = pick(POOL, p, c, ages(ap(k, 1))); B = pick(POOL, p, c, ages(ap(k, 2)));
                if isempty(A) || isempty(B), continue; end
                chi2 = (z(A.coh_poi) - z(B.coh_poi)).^2 ./ (1 / (2 * A.L) + 1 / (2 * B.L));
                rows(end+1, :) = {repmat(p, numel(Freq), 1), repmat(c, numel(Freq), 1), repmat(A.age_group, numel(Freq), 1), ...
                    repmat(B.age_group, numel(Freq), 1), Freq, A.coh_poi, B.coh_poi, chi2, chi2 > 3.84}; %#ok<AGROW>
                for b = 1:size(bands, 1)
                    m = Freq >= bands(b, 1) & Freq <= bands(b, 2);
                    brows(end+1, :) = {p, c, A.age_group, B.age_group, sprintf('%g-%g', bands(b, :)), ...
                        mean(A.coh_poi(m)) - mean(B.coh_poi(m)), max(chi2(m)), mean(chi2(m) > 3.84)}; %#ok<AGROW>
                end
            end
        end
    end
    D = table(vertcat(rows{:, 1}), vertcat(rows{:, 2}), vertcat(rows{:, 3}), vertcat(rows{:, 4}), vertcat(rows{:, 5}), ...
        vertcat(rows{:, 6}), vertcat(rows{:, 7}), vertcat(rows{:, 8}), vertcat(rows{:, 9}), 'VariableNames', ...
        {'pair_name','condition','group_1','group_2','freq_Hz','coherence_1','coherence_2','chi2','above_3_84'});
    DB = cell2table(brows, 'VariableNames', {'pair_name','condition','group_1','group_2','band_Hz', ...
        'coherence_difference','max_chi2','frac_freq_above_3_84'});
    writetable(D, fullfile(outDir, 'DIFFERENCE_TESTS.csv'));
    writetable(DB, fullfile(outDir, 'DIFFERENCE_TESTS_BANDS.csv'));

    % ---- step 4: homogeneity across participants within each pool
    grp = strings(numel(PART), 1);
    for i = 1:numel(PART), grp(i) = string(C.groups(char(PART(i).subject))); end
    hrows = {};
    for R = POOL
        sel = string({PART.pair_name})' == R.pair_name & string({PART.condition})' == R.condition & grp == R.age_group;
        E = PART(sel); k = numel(E);
        if k < 2, continue; end
        Zi = z([E.coh_poi]);                 % nFreq x k
        Li = [E.L];
        chi2 = 2 * (sum(Li .* Zi.^2, 2) - sum(Li .* Zi, 2).^2 / sum(Li));
        crit = chi2inv(0.95, k - 1);
        for b = 1:size(bands, 1)
            m = Freq >= bands(b, 1) & Freq <= bands(b, 2);
            hrows(end+1, :) = {R.pair_name, R.condition, R.age_group, sprintf('%g-%g', bands(b, :)), k, k - 1, ...
                mean(chi2(m)), crit, mean(chi2(m) > crit)}; %#ok<AGROW>
        end
    end
    H = cell2table(hrows, 'VariableNames', {'pair_name','condition','age_group','band_Hz','n_participants','dof', ...
        'mean_chi2','chi2_crit95','frac_freq_heterogeneous'});
    writetable(H, fullfile(outDir, 'HOMOGENEITY.csv'));
    save(fullfile(matDir, 'TESTS.mat'), 'D', 'DB', 'H');
    disp(DB(DB.max_chi2 > 3.84, :)); disp(H);
end

function R = pick(POOL, p, c, a)
    R = POOL(string({POOL.pair_name}) == p & string({POOL.condition}) == c & string({POOL.age_group}) == a);
end
