-- Only applied to The Wolves shared instance. Original logic unchanged for non-family signups.
CREATE OR REPLACE FUNCTION public.gdc_handle_signup()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
        auth_phone text := coalesce(new.phone, '');
begin
  -- Route only new family-tree registrations away from the club. This marker grants no roles.
  if meta->>'application' = 'nguyen-ngoc-family-tree' then return new; end if;
  insert into public.gdc_members
    (id, full_name, email, phone, role, status, nickname, gender, birth_year, hand, paddle)
  values (new.id, left(coalesce(meta->>'full_name',''),150), coalesce(new.email,''),
    case when auth_phone <> '' then '+' || ltrim(auth_phone, '+') else left(coalesce(meta->>'phone',''),30) end,
    'member', 'pending', left(coalesce(meta->>'nickname',''),80),
    case when meta->>'gender' in ('Nam','Nữ') then meta->>'gender' else '' end,
    case when coalesce(meta->>'birth_year','') ~ '^[0-9]{4}$' then
      case when (meta->>'birth_year')::integer between 1940 and extract(year from current_date)::integer then (meta->>'birth_year')::integer end end,
    case when meta->>'hand' in ('Tay phải','Tay trái') then meta->>'hand' else '' end,
    left(coalesce(meta->>'paddle',''),120));
  return new;
end; $function$
;
