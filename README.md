# 卫星CDN订阅请求随机接入联合仿真框架

## 项目概述

本框架整合了两个研究方向：
1. **卫星CDN多播** - 基于内容流行度的卫星多波束多播缓存分发
2. **IoT随机接入** - LoRa调制下的卫星上行随机接入性能分析

### 核心创新点
将CDN边缘节点的**多播组订阅请求**建模为随机接入问题，分析接入质量对CDN整体性能的影响。

## 文件结构

```
joint_simulation/
│
├── config_parameters.m              # 模块1: 参数配置
├── generate_subscription_scenario.m # 模块2: 订阅场景生成
├── calculate_satellite_visibility.m # 模块3: 卫星可见性计算
├── simulate_random_access.m         # 模块4: 随机接入仿真
├── evaluate_cdn_performance.m       # 模块5: CDN性能评估
├── lora_subscription_tx.m           # 模块6a: LoRa发射机
├── lora_subscription_rx.m           # 模块6b: LoRa接收机
├── main_joint_simulation.m          # 模块7: 主仿真控制
├── helper_functions.m               # 模块8: 辅助函数
└── README.md                        # 说明文档
```

## 模块详解

### 模块1: config_parameters.m
统一配置所有仿真参数，确保CDN系统和随机接入系统参数一致性。

**主要参数类别：**
- CDN系统参数 (内容数、缓存容量、流行度参数)
- 卫星系统参数 (星座配置、轨道参数)
- 多播系统参数 (波束数、组数)
- 订阅请求参数 (消息大小、更新周期)
- LoRa物理层参数 (扩频因子、带宽、功率)
- 仿真控制参数 (迭代次数、随机种子)

### 模块2: generate_subscription_scenario.m
生成订阅请求场景。

**功能：**
1. 基于Zipf分布生成内容流行度
2. 社区检测与多播组分配
3. 节点地理位置生成
4. 订阅请求消息创建

### 模块3: calculate_satellite_visibility.m
计算Walker星座下每个节点的卫星可见性。

**功能：**
1. 生成Walker-Delta/Walker-Star星座轨道
2. 计算节点-卫星几何关系
3. 判断可见性窗口
4. 输出服务卫星选择

### 模块4: simulate_random_access.m
模拟四种随机接入方案。

**接入方案：**
| Case | 名称 | 描述 |
|------|------|------|
| 1 | 纯ALOHA | 随机时间发送，无调度 |
| 2 | 调度接入 | 仅在卫星可见时发送 |
| 3 | 带重复调度 | 可见窗口内多次发送副本 |
| 4 | 轮询调度 | 理想无干扰情况 |

**输出指标：**
- 订阅成功率
- PER (误包率)
- 能耗

### 模块5: evaluate_cdn_performance.m
评估CDN性能，对比理想情况与实际情况。

**改进模型：**
```
传统模型: Cache-Hit = f(流行度, 缓存容量)
改进模型: Cache-Hit = f(流行度, 缓存容量, 订阅成功率)
```

**输出：**
- 缓存命中率对比
- 带宽流量对比
- 成本分析

### 模块6: lora_subscription_tx.m / lora_subscription_rx.m
LoRa物理层收发模块（简化版）。

**订阅消息格式：**
```
| 类型(1B) | 节点ID(2B) | 组ID(1B) | 时间戳(4B) | CRC(2B) |
```

### 模块7: main_joint_simulation.m
主控制脚本，协调整个仿真流程。

**仿真流程：**
```
参数配置 → 场景生成 → 可见性计算 → 多方案仿真 → 结果汇总 → 图表生成
```

## 使用方法

### 运行完整仿真
```matlab
% 在MATLAB中运行
cd joint_simulation/
[results, all_data] = main_joint_simulation();
```

### 单独运行某个模块
```matlab
% 参数配置
params = config_parameters();

% 仅生成订阅场景
[subscription_scenario, cdn_state] = generate_subscription_scenario(params);

% 仅计算卫星可见性
[visibility, sat_state] = calculate_satellite_visibility(params, subscription_scenario.node_assignments);
```

### 自定义参数
修改 `config_parameters.m` 中的参数值：
```matlab
% 修改缓存容量
params.cdn.cache_capacity = 30;

% 修改接入方案
params.sim.access_case = 3;  % 使用Case 3
```

## 输出结果

### 控制台输出
```
【接入性能对比】
  方案                  成功率      PER        能耗(J)
  Case 1: 纯ALOHA        45.2%     54.8%        125.30
  Case 2: 调度接入       78.5%     21.5%         98.20
  Case 3: 带重复调度     92.1%      7.9%        245.60
  Case 4: 轮询调度       99.3%      0.7%         85.10

【CDN性能对比】
  理想缓存命中率: 68.50%
  方案                  实际命中率   性能下降    成本增加
  Case 1: 纯ALOHA        31.20%     54.45%      89.30%
  Case 2: 调度接入       53.80%     21.46%      35.20%
  Case 3: 带重复调度     63.10%      7.89%      12.80%
  Case 4: 轮询调度       67.90%      0.88%       2.10%
```

### 图表输出
1. **接入性能对比图** - 成功率、PER、能耗柱状图
2. **CDN性能对比图** - 缓存命中率、性能下降、成本增加
3. **缓存容量扫描曲线** - 不同缓存容量下的性能
4. **各组有效节点数** - 多播组订阅情况

### 文件输出
结果保存为 `.mat` 文件，包含完整仿真数据。

## 依赖关系

```
main_joint_simulation.m
    │
    ├── config_parameters.m
    │
    ├── generate_subscription_scenario.m
    │       └── (内部调用 zipfrnd_custom, uniformrnd_custom)
    │
    ├── calculate_satellite_visibility.m
    │
    ├── simulate_random_access.m
    │       ├── simulate_case1_aloha
    │       ├── simulate_case2_scheduled
    │       ├── simulate_case3_repetition
    │       └── simulate_case4_roundrobin
    │
    └── evaluate_cdn_performance.m
```

## 扩展开发

### 添加新的接入方案
在 `simulate_random_access.m` 中添加新函数：
```matlab
case 5
    [success, attempts, PER, energy] = simulate_case5_new_method(...);
```

### 修改信道模型
修改 `simulate_random_access.m` 中的 `StG_PathLoss_Simple` 函数。

### 添加新的统计指标
在 `evaluate_cdn_performance.m` 中添加新的计算逻辑。

## 参考文献

1. CDN论文: M. Luglio et al., "Satellite multi-beam multicast support for an efficient community-based CDN," Computer Networks, 2022
2. 随机接入论文: C.C. Chan et al., "Performance Evaluation of Random Access Methods for IoT-over-Satellite," Remote Sensing, 2022

## 作者

毕业设计联合仿真框架

## 版本历史

- v1.0: 初始版本，实现四种接入方案对比
