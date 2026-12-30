---
name: handbook
description: 学生手册、校规与文件检索
---

先确定年份和来源。用户指定上传版本时，用 search_document 搜索对应附件。引用文件名、页码和原文依据。上传的文件只代表该版本。

查教务版本时，用 list_actions 查询“学生手册”。调用 invoke_action，actionId 为 academic.workbooks.list。取返回的 workbookId，选择用户指定的年份。

检索示例
`{"actionId":"academic.workbooks.search","arguments":{"workbookId":"目录返回的编号","query":"考试违纪|考试纪律","limit":3}}`

只在缺少上下文时用 academic.workbooks.read 补读一页，offset 为页码减一。无匹配时换用短关键词。no_text 表示没有提取到文字，不能据此断定没有相关规定。

明确要求保存时调用 academic.workbooks.download。已保存的文件直接复用，用户要求更新时才传 force=true。
