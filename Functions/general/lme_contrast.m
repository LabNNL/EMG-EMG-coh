function st = lme_contrast(mdl, L, HC)
% One linear contrast L * beta of the fixed effects of a fitted model:
% estimate, SE, 95% CI, df, p and Cohen's d. For a LinearMixedModel the test
% is coefTest with HC.lme.df_method (default 'satterthwaite') and
% d = estimate / sqrt(random-intercept variance + residual variance), as in
% gait_stats (whose local contrast_row computes the same; not yet switched
% to this file). For a LinearModel the test uses the residual df and
% d = estimate / RMSE. L is a row vector over mdl.Coefficients.

    dfMethod = 'satterthwaite';
    if nargin >= 3 && isfield(HC, 'lme') && isfield(HC.lme, 'df_method'), dfMethod = HC.lme.df_method; end

    L = reshape(L, 1, []);
    beta = mdl.Coefficients.Estimate;
    est = L * beta;
    se = sqrt(L * mdl.CoefficientCovariance * L');
    if isa(mdl, 'LinearMixedModel')
        [p, ~, ~, df] = coefTest(mdl, L, 0, 'DFMethod', dfMethod);
        [psi, mse] = covarianceParameters(mdl);
        sdTot = sqrt(psi{1}(1) + mse);
    else
        p = coefTest(mdl, L);
        df = mdl.DFE;
        sdTot = mdl.RMSE;
    end
    tc = tinv(0.975, df);
    st = struct('estimate', est, 'se', se, 'ci_low', est - tc * se, 'ci_high', est + tc * se, ...
        'df', df, 'p', p, 'cohens_d', est / sdTot);
end
