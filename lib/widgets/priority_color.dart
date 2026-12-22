import 'package:flutter/material.dart';
import '../models/task_item.dart';

extension PriorityColor on TaskPriority {
  Color get color => Color(colorValue);
}
