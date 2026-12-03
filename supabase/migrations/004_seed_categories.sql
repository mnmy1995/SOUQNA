-- أقسام افتراضية لسوقنا. يمكن تعديلها أو إضافة أقسام أخرى لاحقاً.
insert into public.categories (name_ar, slug, icon, sort_order, is_active) values
 ('السيارات','cars','directions_car',1,true),
 ('العقارات','real-estate','home_work',2,true),
 ('الموبايلات والإلكترونيات','electronics','devices',3,true),
 ('الأثاث والمنزل','furniture','chair',4,true),
 ('الملابس والأزياء','fashion','checkroom',5,true),
 ('وظائف وخدمات','jobs-services','work',6,true),
 ('الحيوانات والطيور','animals','pets',7,true),
 ('الرياضة والهوايات','sports','sports_soccer',8,true),
 ('الأجهزة المنزلية','home-appliances','kitchen',9,true),
 ('أخرى','other','category',10,true)
on conflict (slug) do update set name_ar=excluded.name_ar, icon=excluded.icon, sort_order=excluded.sort_order, is_active=true;
