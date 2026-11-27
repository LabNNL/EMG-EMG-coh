% CC_TEST_PARTIAL_COHERENCE  Tests of cc_partial_coherence on simulated data.
%
% 1. Algebra: against an independent computation, per bin, from the inverse
%    of the full spectral matrix G = inv(S): the partial coherence of x and y
%    given all other signals is |G_xy|^2 / (G_xx G_yy). Must agree to 1e-10.
% 2. Behaviour, on complex Gaussian "wavelet coefficients" (N = 10 cycles per
%    bin, M bins), with known structure:
%    a. x = s + e1, y = -s + e2 (true coherence 0.25), a = s + 0.1 e3:
%       removing a must bring the coherence down to the floor of N-1 cycles;
%       removing an independent b must leave it at the level of N-1 cycles.
%    b. s = s1 + s2, a = s1, b = s2: removing a leaves the s2 coupling
%       (x|a = s2 + e1, y|a = -s2 + e2: true partial coherence 0.25);
%       removing a and b gives the floor of N-2.
% Floors and levels are compared with plain coherence estimated on the
% matching number of cycles, so the test does not rely on a bias formula.

here = fileparts(mfilename('fullpath'));
addpath(here);
rng(7);
N = 10; M = 20000;
cn = @(varargin) (randn(varargin{:}) + 1i * randn(varargin{:})) / sqrt(2);
spec = @(U, V) mean(U .* conj(V), 2);
mk = @(x, y, a, b) struct('xx', spec(x, x), 'yy', spec(y, y), 'aa', spec(a, a), 'bb', spec(b, b), ...
    'xy', spec(x, y), 'xa', spec(x, a), 'xb', spec(x, b), 'ya', spec(y, a), 'yb', spec(y, b), 'ab', spec(a, b));
pass = true;
report = @(name, ok, msg) fprintf('%-62s %s  %s\n', name, string(ok).replace(["true", "false"], ["PASS", "FAIL"]), msg);

%% 1. Algebra against the inverse of the full spectral matrix
s = cn(M, N); x = s + cn(M, N); y = -s + cn(M, N); a = 0.7 * s + cn(M, N); b = cn(M, N) + 0.3 * a;
S = mk(x, y, a, b);
cAB = cc_partial_coherence(S, "ab"); cA = cc_partial_coherence(S, "a");
nb = 500; refAB = nan(nb, 1); refA = nan(nb, 1);
for k = 1:nb
    U = [x(k, :); y(k, :); a(k, :); b(k, :)];
    Sm = (U * U') / N;                 % Sm(i,j) = <U_i conj(U_j)>
    G = inv(Sm);
    refAB(k) = abs(G(1, 2))^2 / (G(1, 1) * G(2, 2));
    G3 = inv(Sm(1:3, 1:3));
    refA(k) = abs(G3(1, 2))^2 / (G3(1, 1) * G3(2, 2));
end
e1 = max(abs(real(cAB(1:nb)) - real(refAB))); e2 = max(abs(real(cA(1:nb)) - real(refA)));
ok = e1 < 1e-10 && e2 < 1e-10; pass = pass && ok;
report('1. two removed / one removed = inverse of the spectral matrix', ok, sprintf('max diff %.1e / %.1e', e1, e2));

%% 2a. Common source removed / independent signal removed
s = cn(M, N); x = s + cn(M, N); y = -s + cn(M, N); a = s + 0.1 * cn(M, N); b = cn(M, N);
S = mk(x, y, a, b);
plainN = mean(cc_partial_coherence(S, "none"));
% references on N-1 and N-2 cycles: plain coherence of the same structure, and of independent noise
xr = x(:, 1:N-1); yr = y(:, 1:N-1);
lvlN1 = mean(abs(spec(xr, yr)).^2 ./ (spec(xr, xr) .* spec(yr, yr)));
u = cn(M, N - 1); v = cn(M, N - 1); floorN1 = mean(abs(spec(u, v)).^2 ./ (spec(u, u) .* spec(v, v)));
u = cn(M, N - 2); v = cn(M, N - 2); floorN2 = mean(abs(spec(u, v)).^2 ./ (spec(u, u) .* spec(v, v)));
pa = mean(cc_partial_coherence(S, "a")); pb = mean(cc_partial_coherence(S, "b")); pab = mean(cc_partial_coherence(S, "ab"));
fprintf('\nPlain coherence, N = %d: %.3f (true 0.25 + bias); N-1 level %.3f; floors N-1 %.3f, N-2 %.3f\n', N, plainN, lvlN1, floorN1, floorN2);
ok = abs(pa - floorN1) < 0.01; pass = pass && ok;
report('2a. remove the common source: down to the N-1 floor', ok, sprintf('%.3f vs %.3f', pa, floorN1));
ok = abs(pb - lvlN1) < 0.01; pass = pass && ok;
report('2a. remove an independent signal: stays at the N-1 level', ok, sprintf('%.3f vs %.3f', pb, lvlN1));
ok = abs(pab - floorN2) < 0.01; pass = pass && ok;
report('2a. remove source + independent: down to the N-2 floor', ok, sprintf('%.3f vs %.3f', pab, floorN2));

%% 2b. Source split over two signals
s1 = cn(M, N); s2 = cn(M, N); x = s1 + s2 + cn(M, N); y = -(s1 + s2) + cn(M, N);
S = mk(x, y, s1, s2);
pa = mean(cc_partial_coherence(S, "a")); pab = mean(cc_partial_coherence(S, "ab"));
% level for "a removed": x|a = s2 + e1, y|a = -s2 + e2 estimated on N-1 cycles
u = s2(:, 1:N-1) + cn(M, N - 1); v = -s2(:, 1:N-1) + cn(M, N - 1);
lvlA = mean(abs(spec(u, v)).^2 ./ (spec(u, u) .* spec(v, v)));
ok = abs(pa - lvlA) < 0.01; pass = pass && ok;
report('2b. remove half of the source: the other half stays', ok, sprintf('%.3f vs %.3f', pa, lvlA));
ok = abs(pab - floorN2) < 0.01; pass = pass && ok;
report('2b. remove both halves: down to the N-2 floor', ok, sprintf('%.3f vs %.3f', pab, floorN2));

fprintf('\n%s\n', string(pass).replace(["true", "false"], ["ALL TESTS PASS", "SOME TESTS FAIL"]));
