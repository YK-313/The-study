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
SIM.err_max = 6000;
SIM.SIR     = -60;           % 固定するSIR [dB] (クロスオーバー点が見えるようSIRとrhoを調整)
SIM.rho     = -23.5:0.5:-20;       % スイープするSIパス電力比 [dB]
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
SIM.AAWinWid   = 16;          % SIチャネル推定の窓幅 W_AA
SIM.ABWinWid   = 16;         % 所望チャネル推定の窓幅 W_AB
SIM.WindModeAB = 'MMSE';     % 'MMSE', 'DFT', 'IFFT', 'MDFT', 'BMDFT', 'Wo'
SIM.WindModeAA = 'MMSE';
SIM.mode       = 'DASIC1';   % 比較対象を切り替え: 'DASIC1'/'DASIC2', 'xb_est1'/'xb_est2'
SIM.detmode    = 'BCJR';
SIM.CSI        = 'true';    % 'false': 完全CSI, 'true': パイロット推定あり
SIM.PilotSym   = 'LTF';      % 'QPSK' or 'LTF'
SIM.PilotMode  = 'simul';    % 'alter' or 'simul'
SIM.modeAB     = 'DASIC2';   % パイロット側を比較する際はここを 'DASIC1'/'DASIC2' に切替
SIM.null       = 'true';     % Nullサブキャリアあり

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
noe_raw = zeros(size(rho_list));
nod_raw = zeros(size(rho_list));

%%%%%%%%%%%%%%
%%%% Task %%%%
%%%%%%%%%%%%%%
parfor idx = 1:length(rho_list)
    % 各ワーカー用のローカルSIM構造体を作成し、スカラーのrhoを代入
    SIM_local = SIM;
    SIM_local.rho = rho_list(idx);

    % 既存の main_task_nullsub_DASIC を無改変で呼び出し
    RES = main_task_nullsub_DASIC(SIM_local.SNR, idx, SIM_local, G);

    noe_raw(idx) = RES.noe;
    nod_raw(idx) = RES.nod;
end

elapsedTime = etime(clock, startTime);
fprintf('Elapsed time is %2.1f seconds\n', elapsedTime);

% ==========================================
% 結果の集計 (分割したタスクをrhoごとに合算)
% ==========================================
BER = zeros(size(SIM.rho));
for i = 1:length(SIM.rho)
    target_rho = SIM.rho(i);
    idx_match = (rho_list == target_rho);
    BER(i) = sum(noe_raw(idx_match)) / sum(nod_raw(idx_match));
end

switch(SIM.plot)
    case {'Rho'}
        figure(1); semilogy(SIM.rho, BER, '-o', 'LineWidth', 2.0); grid on; hold on;
        xlabel('\rho [dB]'); ylabel('BER');
    case {'ResSi'}
        plot_BER_ResSi
end