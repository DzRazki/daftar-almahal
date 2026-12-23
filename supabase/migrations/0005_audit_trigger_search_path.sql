-- إصلاح تنبيه الأمان: تثبيت search_path لدالة منع تعديل سجل التدقيق.
alter function private.audit_append_only() set search_path = '';
