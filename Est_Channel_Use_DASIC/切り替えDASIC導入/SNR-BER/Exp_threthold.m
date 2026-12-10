%% 閾値決定用メインスクリプト (Nullサブキャリア・オーバーサンプリング・最新CSI推定対応ver)
clear
clc
startTime = clock;

%%%%%%%%%%%%%%%%%%%%
%%%% Parameters %%%%
%%%%%%%%%%%%%%%%%%%%
%% Simulation parameter
SIM.SNR     = 12;            % 固定するSNR [dB] (例: 10 dB)
SIM.w_loop  = 5;
SIM.nsamp   = 3 * 10^SIM.w_loop;
SIM.err_max = 1000;
SIM.SIR     = -60;           % 固定するSIR [dB] (クロスオーバー点が見えるようSIRとrhoを調整)
SIM.rho     = -25:1:-15;       % スイープするSIパス電力比 [dB]
SIM.Nrho    = -3;
SIM.nsym    = 64;            % サブキャリア数 K
SIM.ndata   = SIM.nsym;
SIM.over    = 2;             % オーバーサンプリング係数 gamma
SIM.delayA  = 1;             % SI遅延サンプル数 tau
SIM.delayB  = 2;
SIM.int     = 1;             % インタリーバ 1:あり, 2:なし
SIM.AA      = 2;             % AA間パス数 (最新論文準拠: 2)
SIM.AB      = 16;            % AB間パス数
SIM.LLRclip = 1e10;
G.Q         = 4;             % 変調次数 (QPSK)
G.ml        = log2(G.Q);

% ウィンドウ・推定・動作モード設定 (new_main_f_DASIC.m 準拠)
SIM.null       = 'true';     % Nullサブキャリアあり
SIM.mode       = 'xb_est1';   % 比較対象を切り替え: 'DASIC1'/'DASIC2', 'xb_est1'/'xb_est2'

SIM.AAWinWid   = 16;          % SIチャネル推定の窓幅 W_AA
SIM.ABWinWid   = 16;         % 所望チャネル推定の窓幅 W_AB
SIM.WindModeAB = 'MMSE';     % 'MMSE', 'DFT', 'IFFT', 'MDFT', 'BMDFT', 'Wo'
SIM.WindModeAA = 'MMSE';
SIM.detmode    = 'BCJR';

SIM.CSI            = 'true';  % 'false': 完全CSI, 'true': パイロット推定あり
SIM.PilotSym   = 'LTF';      % 'QPSK' or 'LTF'
SIM.PilotMode  = 'simul';    % 'alter' or 'simul'
SIM.modeAB         = 'Adap';  % 適応切り替えモード(Perfect,WoSIC,DASIC1,DAAIC2,Adap,SIC)
SIM.RefSNR_dB             = 12;   % 閾値を決定した基準SNR [dB]
SIM.PilotThresh_dB = -3.0;    % パイロット部切り替え閾値 [dB]

SIM.plot       = 'ResSi';    % 'Rho' or 'ResSi'

%% 残留SIの平均電力 (理論値 I_1) を計算
fft_ptA = SIM.over * SIM.ndata;
SIM.ResSi = zeros(size(SIM.rho));
P_b = 1; % 所望チャネルの総エネルギーは 1 に正規化

for idx = 1:length(SIM.rho)
    if SIM.AA == 1
        SIM.ResSi(idx) = 0;
    else
        % 各遅延波の電力比 (直接波基準)
        rho_lin = zeros(SIM.AA, 1);
        rho_lin(1) = 1;
        for rr = 2:SIM.AA
            rho_lin(rr) = 10^((SIM.rho(idx) + SIM.Nrho * (rr - 2)) / 10);
        end
        % 総SI電力 (P_b * 10^(-SIR/10)) に正規化
        P_aa_paths = (rho_lin / sum(rho_lin)) * (P_b * 10^(-SIM.SIR / 10));

        % 連続サブキャリア (Delta k = 1) における1段DASIC後の残留SI電力
        res_si = 0;
        for dd = 2:SIM.AA
            tau_d = SIM.delayA * (dd - 1);
            res_si = res_si + 4 * P_aa_paths(dd) * (sin(pi * tau_d / fft_ptA))^2;
        end
        SIM.ResSi(idx) = res_si;
    end
end

% ==========================================
% タスク分割処理 (並列計算の効率化)
% ==========================================
num_split = 5; % 1つのrhoあたり5分割

SIM.nsamp   = ceil(SIM.nsamp / num_split);
SIM.err_max = ceil(SIM.err_max / num_split);

% rhoリストを複製
rho_list = repmat(SIM.rho, 1, num_split);

% 結果格納用配列
noe_raw      = zeros(size(rho_list));
nod_raw      = zeros(size(rho_list));
nod_p_raw    = zeros(size(rho_list)); % パケット総数
pilot_s2_raw = zeros(size(rho_list)); % 2段目選択回数

%%%%%%%%%%%%%%
%%%% Task %%%%
%%%%%%%%%%%%%%
parfor idx = 1:length(rho_list)
    SIM_local = SIM;
    SIM_local.rho = rho_list(idx);

    RES = main_task_nullsub_DASIC(SIM_local.SNR, idx, SIM_local, G);

    noe_raw(idx)      = RES.noe;
    nod_raw(idx)      = RES.nod;
    nod_p_raw(idx)    = RES.nod_p;
    pilot_s2_raw(idx) = RES.pilot_stage2_cnt;
end

elapsedTime = etime(clock, startTime);
fprintf('Elapsed time is %2.1f seconds\n', elapsedTime);

% ==========================================
% 結果の集計 (分割したタスクをrhoごとに合算)
% ==========================================
BER = zeros(size(SIM.rho));
pilot_s2_ratio = zeros(size(SIM.rho));

fprintf('\n=== Pilot Stage-2 Selection Ratio (Threshold = %.2f dB) ===\n', SIM.PilotThresh_dB);
for i = 1:length(SIM.rho)
    target_rho = SIM.rho(i);
    idx_match = (rho_list == target_rho);
    
    BER(i) = sum(noe_raw(idx_match)) / sum(nod_raw(idx_match));
    
    total_pkt = sum(nod_p_raw(idx_match));
    s2_cnt    = sum(pilot_s2_raw(idx_match));
    pilot_s2_ratio(i) = (s2_cnt / total_pkt) * 100;
    
    fprintf('rho = %6.2f dB | Residual ISR = %6.2f dB | Stage-2 Ratio = %6.2f%% (%d / %d)\n', ...
        target_rho, 10*log10(SIM.ResSi(i)), pilot_s2_ratio(i), s2_cnt, total_pkt);
end

total_all_pkt = sum(nod_p_raw);
total_all_s2  = sum(pilot_s2_raw);
fprintf('------------------------------------------------------------\n');
fprintf('Overall Pilot Stage-2 Ratio: %.2f%% (%d / %d)\n\n', ...
    (total_all_s2 / total_all_pkt) * 100, total_all_s2, total_all_pkt);

switch(SIM.plot)
    case {'Rho'}
        figure(1); semilogy(SIM.rho, BER, '-o', 'LineWidth', 2.0); grid on; hold on;
        xlabel('\rho [dB]'); ylabel('BER');
    case {'ResSi'}
        plot_BER_ResSi
end