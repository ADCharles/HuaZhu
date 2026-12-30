---
name: physics
description: 物理实验计算
---

先获取实验参数定义，再把完整数据交给本地计算。

先用 get_physics_schema 核对 experimentId、必填字段和单位。调用 calculate_physics 时将测量数据放在 data 中，缺失的观测值由用户提供。
