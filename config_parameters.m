function params = config_parameters()
% CONFIG_PARAMETERS 统一配置联合仿真参数（优化版）
%
% 优化内容:
%   1. 调整卫星波束宽度，提高可见性
%   2. 优化接入成功概率模型参数
%   3. 调整订阅窗口时长

    %% ==================== CDN系统参数 ====================
    params.cdn.tot_contents = 100;              % 内容总数
    params.cdn.cache_capacity = 20;             % 缓存容量
    params.cdn.num_caches_per_beam = 4;         % 每波束缓存节点数
    params.cdn.requests_per_cache = 1000;       % 每节点请求数
    
    
    % 流行度参数
    params.cdn.alpha = 1.03;                    % Zipf分布参数
    params.cdn.percent_zipf = 0.5;              % Zipf请求占比（提高相关性）
    
    % 成本参数
    params.cdn.terr_cost = 1;                   % 地面网络单位成本
    params.cdn.sat_cost = 5;                    % 卫星传输单位成本
    params.cdn.arch_cost = 0.5;                 % 存储归档成本
    params.cdn.GB_per_content = 2;              % 每内容大小(GB)
    
    %% ==================== 卫星系统参数 ====================
    % Walker星座参数
    params.sat.N_satellites = 480;              % 卫星总数
    params.sat.inclination = 53;                % 轨道倾角(度) - 调整为Starlink配置
    params.sat.N_planes = 32;                   % 轨道面数 - 增加覆盖
    params.sat.F_phasing = 1;                   % 相位因子
    params.sat.altitude = 550e3;                % 轨道高度(m)
    params.sat.beamwidth = 120;                 % 卫星天线波束宽度(度) - 扩大覆盖
    
    % 计算派生参数
    params.sat.R_earth = 6371e3;                % 地球半径(m)
    params.sat.r_orbit = params.sat.R_earth + params.sat.altitude;
    params.sat.alpha_ratio = params.sat.R_earth / params.sat.r_orbit;
    
    %% ==================== 多播系统参数 ====================
    params.mcast.N_beams = 80;                  % 卫星波束数
    params.mcast.N_communities = 3;             % 每波束社区数
    params.mcast.N_groups = 5;                  % 多播组数
    
    %% ==================== 订阅请求参数（新增）====================
    % 订阅消息参数
    params.subscribe.message_size = 20;         % 订阅消息大小(bytes)
    params.subscribe.update_period = 3600;      % 热度更新周期(s)
    params.subscribe.window_duration = 600;     % 订阅窗口时长(s) - 增加到10分钟
    params.subscribe.max_retries = 3;           % 最大重试次数
    
    % 订阅节点参数
    params.subscribe.N_nodes = params.cdn.num_caches_per_beam * params.mcast.N_beams;
    
    %% ==================== Random Access参数 ====================
    % LoRa物理层参数
    params.lora.SF = 7;                         % 扩频因子
    params.lora.BW = 125e3;                     % 带宽(Hz)
    params.lora.fc = 921.6e6;                   % 载波频率(Hz)
    params.lora.CR = 1;                         % 编码率
    params.lora.n_preamble = 8;                 % 前导码符号数
    
    % 发射参数
    params.lora.Tx_power = 30;                  % 发射功率(dBm) - 提高功率
    params.lora.Fs = 10e6;                      % 采样频率(Hz)
    
    % 接收参数
    params.lora.NF = 6;                         % 噪声系数(dB)
    params.lora.T_noise = 290;                  % 噪声温度(K)
    
    % 信道参数 - 调整为更理想的条件
    params.channel.env = [0.3, 0, 0.5, 3, 1];   % 改善信道条件
    
    % 接入成功概率模型参数（新增）
    params.access.base_success_prob = 0.85;     % 基础成功概率
    params.access.collision_factor = 0.3;       % 碰撞影响因子
    params.access.channel_factor = 0.1;         % 信道影响因子
    
    %% ==================== 仿真控制参数 ====================
    params.sim.N_iterations = 100;              % 仿真迭代次数
    params.sim.dt = 2;                          % 时间步长(s)
    params.sim.random_seed = 42;                % 随机种子
    
    %% ==================== 接入方案选择 ====================
    % Case 1: 纯ALOHA
    % Case 2: 调度接入
    % Case 3: 带重复调度接入
    % Case 4: 轮询调度
    params.sim.access_case = 2;                 % 默认使用调度接入
    
    %% ==================== 输出控制 ====================
    params.output.verbose = true;               % 详细输出
    params.output.save_results = true;          % 保存结果
    params.output.plot_figures = true;          % 绘制图形
    params.output.result_dir = './results/';    % 结果目录

end
