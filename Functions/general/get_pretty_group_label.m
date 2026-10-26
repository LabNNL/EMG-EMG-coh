function lbl = get_pretty_group_label(gv, groupField, C) %#ok<INUSL>
% Figure label for a group value; see display_label. Loads the config when
% C is not passed (kept for the stage g plots that do not receive C).
    persistent Ccache
    if nargin < 3 || isempty(C)
        if isempty(Ccache)
            Ccache = config_emg();
        end
        C = Ccache;
    end
    lbl = display_label(string(gv), C);
end
