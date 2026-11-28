function spmInfo = run_spm_age_continuous_on_spectrum(T, ageYears, freqRef, HS)
% SPM / SnPM regression of each participant's spectrum (one row of T per
% participant, conditions and legs already averaged) on age in years,
% two-tailed, with the settings of the other spectrum SPMs
% (make_spectrum_spm_params: SnPM iterations, seed, alpha). Also returns the
% least-squares slope per 10 years and its 95 % CI at every frequency.

    spmInfo = struct('ok', false, 'label', '', 'spmi', [], 'n', 0, 'slope10', [], 'ci10', [], 'testName', "");
    try
        Y = cell2mat(cellfun(@(s) s(:)', T.Spectrum, 'UniformOutput', false));
        x = ageYears(:);
        keep = isfinite(x) & all(isfinite(Y), 2);
        Y = Y(keep, :); x = x(keep);
        assert(size(Y, 2) == numel(freqRef), 'spectrum width differs from the frequency axis');
        assert(numel(x) >= 5, 'fewer than 5 participants');

        P = make_spectrum_spm_params(HS);
        if P.use_nonparametric
            spm = spm1d.stats.nonparam.regress(Y, x);
            spmInfo.testName = "SnPM regression";
        else
            spm = spm1d.stats.regress(Y, x);
            spmInfo.testName = "SPM regression";
        end
        spmInfo.spmi = infer_spm_object_switch(spm, P, true);

        % slope and 95 % CI at every frequency (ordinary least squares)
        n = numel(x); xc = x - mean(x);
        b = (xc' * (Y - mean(Y, 1))) / (xc' * xc);
        res = Y - mean(Y, 1) - xc * b;
        se = sqrt(sum(res.^2, 1) / (n - 2) / (xc' * xc));
        tq = tinv(0.975, n - 2);
        spmInfo.slope10 = 10 * b;
        spmInfo.ci10 = 10 * [b - tq * se; b + tq * se];
        spmInfo.n = n;
        spmInfo.ok = true;
        spmInfo.label = sprintf('%s, n = %d', spmInfo.testName, n);
    catch ME
        spmInfo.label = sprintf('Continuous-age spectrum SPM failed: %s', ME.message);
        warning('%s', spmInfo.label);
    end
end
