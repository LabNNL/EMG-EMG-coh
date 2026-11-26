function S = vc_style()
% Colours and markers for the validity-check figures: age groups in the
% reference categorical order (blue, orange, aqua, yellow), with a marker per
% group so that scatter plots do not rely on colour alone.
    S.age_cols = [42 120 214; 235 104 52; 27 175 122; 237 161 0] / 255;
    S.age_markers = {'o', 's', '^', 'd'};
    S.ink = [0.32 0.32 0.31];
    S.grid = [0.85 0.85 0.84];
end
