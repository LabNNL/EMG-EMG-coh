function S = vc_style()
% Colours and markers for the figures of the read-only checks in Tools/,
% taken from the project palette (C.plotting.colors) so they match the
% pipeline figures: shades of purple for the age groups (young children ->
% adults, light -> dark) and shades of red for the surfaces (Flat -> High).
% Each age group also has a marker, so scatter plots do not rely on colour alone.
    persistent P
    if isempty(P)
        try
            C = config_emg('coherence_metric', "poi");
            P.age = cell2mat(arrayfun(@(a) C.plotting.colors.(char(a)), C.plotting.age_order(:), 'UniformOutput', false));
            P.cond = cell2mat(arrayfun(@(c) C.plotting.colors.(char(c)), C.plotting.condition_order(:), 'UniformOutput', false));
        catch
            P.age = [0.84 0.73 0.92; 0.72 0.55 0.86; 0.56 0.37 0.75; 0.38 0.20 0.54];
            P.cond = [0.95 0.66 0.66; 0.87 0.36 0.36; 0.66 0.10 0.10];
        end
    end
    S.age_cols = P.age;
    S.cond_cols = P.cond;
    S.age_markers = {'o', 's', '^', 'd'};
    S.ink = [0.32 0.32 0.31];
    S.grid = [0.85 0.85 0.84];
    S.window = [0.92 0.92 0.92];        % tested (co-active) window
    S.window_rest = [0.97 0.97 0.96];   % rest of the POI
end
