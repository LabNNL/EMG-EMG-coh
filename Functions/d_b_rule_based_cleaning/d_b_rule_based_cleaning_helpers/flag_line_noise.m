function [status, reasons, M] = flag_line_noise(x, fs, Q)
reasons = strings(0,1);
status  = "PASS";
M = struct();

x0 = x(~isnan(x));
if numel(x0) < fs
    M.line_ratio = NaN;
    return;
end

[Ppos, fpos] = signal_psd(x0, fs, Q);

f1 = 10; f2 = min(450, fs/2 - 1);
totalMask = (fpos >= f1 & fpos <= f2);
totalPow = sum(Ppos(totalMask));

if totalPow <= 0
    M.line_ratio = NaN;
    return;
end

worst = 0;
for fhz = Q.line_hz_candidates
    m = (fpos >= (fhz - Q.line_bandwidth_hz) & fpos <= (fhz + Q.line_bandwidth_hz));
    worst = max(worst, sum(Ppos(m)) / totalPow);
end

M.line_ratio = worst;

if worst > Q.max_line_ratio_fail
    status = "FAIL"; reasons = "line_noise";
elseif worst > Q.max_line_ratio_warn
    status = "WARN"; reasons = "line_noise_warn";
end
end