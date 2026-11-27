function coh = cc_partial_coherence(S, removed)
% CC_PARTIAL_COHERENCE  Partial coherence of x and y with one or two signals
% (a, b) removed, from cycle-averaged spectra (any array shape, element-wise).
%
%   coh = cc_partial_coherence(S, "a" | "b" | "ab" | "none")
%
% S fields: xx, yy, aa, bb (auto-spectra), xy, xa, xb, ya, yb, ab
% (cross-spectra, S.uv = <U conj(V)>). With Z the removed signals,
%   Sxy|Z = Sxy - SxZ * inv(SZZ) * SZy,   Sxx|Z, Syy|Z likewise,
%   coh   = |Sxy|Z|^2 / (Sxx|Z * Syy|Z).
% Not clipped (the caller clips to [0, 1] as stage g does).
% Tested by cc_test_partial_coherence.m.

    switch string(removed)
        case "none"
            coh = abs(S.xy).^2 ./ (S.xx .* S.yy);
        case "a"
            coh = one(S.xy, S.xx, S.yy, S.xa, S.ya, S.aa);
        case "b"
            coh = one(S.xy, S.xx, S.yy, S.xb, S.yb, S.bb);
        case "ab"
            det = S.aa .* S.bb - abs(S.ab).^2;
            % u * inv(SZZ) * v' for u = [Sua Sub], v = [Sva Svb] (so SZv = conj(v))
            q = @(Sua, Sub, Sva, Svb) (Sua .* (S.bb .* conj(Sva) - S.ab .* conj(Svb)) + ...
                                       Sub .* (-conj(S.ab) .* conj(Sva) + S.aa .* conj(Svb))) ./ det;
            Pxy = S.xy - q(S.xa, S.xb, S.ya, S.yb);
            Pxx = S.xx - real(q(S.xa, S.xb, S.xa, S.xb));
            Pyy = S.yy - real(q(S.ya, S.yb, S.ya, S.yb));
            coh = abs(Pxy).^2 ./ (Pxx .* Pyy);
        otherwise
            error('cc_partial_coherence: removed must be "none", "a", "b" or "ab".');
    end
end

function coh = one(Sxy, Sxx, Syy, Sxz, Syz, Szz)
    Pxy = Sxy - Sxz .* conj(Syz) ./ Szz;
    Pxx = Sxx - abs(Sxz).^2 ./ Szz;
    Pyy = Syy - abs(Syz).^2 ./ Szz;
    coh = abs(Pxy).^2 ./ (Pxx .* Pyy);
end
