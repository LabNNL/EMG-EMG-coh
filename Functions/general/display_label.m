function lbl = display_label(names, C)
% Figure label for group codes (e.g. "Adultes" -> "Adults"), read from
% C.plotting.labels. Names without an entry (conditions, pairs, bands) come
% back unchanged. Accepts char, string, cellstr or categorical; returns the
% same shape as a string array (a char row for char input).

    isChar = ischar(names);
    s = string(names);
    lbl = s;
    if isfield(C, 'plotting') && isfield(C.plotting, 'labels')
        L = C.plotting.labels;
        for k = 1:numel(s)
            if ~ismissing(s(k)) && isvarname(s(k)) && isfield(L, s(k))
                lbl(k) = string(L.(s(k)));
            end
        end
    end
    if isChar
        lbl = char(lbl);
    end
end
