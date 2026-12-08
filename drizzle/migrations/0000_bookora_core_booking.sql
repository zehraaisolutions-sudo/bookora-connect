CREATE TABLE public.services (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text NOT NULL, description text NOT NULL, category text NOT NULL, duration_minutes integer NOT NULL CHECK(duration_minutes > 0), buffer_minutes integer NOT NULL DEFAULT 15 CHECK(buffer_minutes >= 0), price_cents integer NOT NULL CHECK(price_cents >= 0));
GRANT SELECT ON public.services TO anon, authenticated;
GRANT ALL ON public.services TO service_role;
ALTER TABLE public.services ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public service catalog" ON public.services FOR SELECT TO anon, authenticated USING (true);
CREATE TABLE public.staff (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text NOT NULL, title text NOT NULL, initials text NOT NULL);
GRANT SELECT ON public.staff TO anon, authenticated;
GRANT ALL ON public.staff TO service_role;
ALTER TABLE public.staff ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public stylist catalog" ON public.staff FOR SELECT TO anon, authenticated USING (true);
CREATE TABLE public.staff_services (staff_id uuid NOT NULL REFERENCES public.staff(id), service_id uuid NOT NULL REFERENCES public.services(id), PRIMARY KEY(staff_id, service_id));
GRANT SELECT ON public.staff_services TO anon, authenticated;
GRANT ALL ON public.staff_services TO service_role;
ALTER TABLE public.staff_services ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public service assignments" ON public.staff_services FOR SELECT TO anon, authenticated USING (true);
CREATE INDEX staff_services_service_idx ON public.staff_services(service_id);
CREATE TABLE public.working_hours (staff_id uuid NOT NULL REFERENCES public.staff(id), weekday integer NOT NULL CHECK(weekday BETWEEN 0 AND 6), start_minute integer NOT NULL DEFAULT 540, end_minute integer NOT NULL DEFAULT 1080, break_start integer NOT NULL DEFAULT 780, break_end integer NOT NULL DEFAULT 840, PRIMARY KEY(staff_id, weekday));
GRANT SELECT ON public.working_hours TO anon, authenticated;
GRANT ALL ON public.working_hours TO service_role;
ALTER TABLE public.working_hours ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public working hours" ON public.working_hours FOR SELECT TO anon, authenticated USING (true);
CREATE TABLE public.appointments (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), reference text NOT NULL UNIQUE DEFAULT upper(encode(gen_random_bytes(12),'hex')), service_id uuid NOT NULL REFERENCES public.services(id), staff_id uuid NOT NULL REFERENCES public.staff(id), starts_at timestamptz NOT NULL, ends_at timestamptz NOT NULL, busy_until timestamptz NOT NULL, customer_name text NOT NULL, customer_email text NOT NULL, customer_phone text NOT NULL, notes text NOT NULL DEFAULT '', price_cents integer NOT NULL, status text NOT NULL DEFAULT 'confirmed' CHECK(status IN ('confirmed','cancelled','completed','pending','no-show')), created_at timestamptz NOT NULL DEFAULT now());
GRANT ALL ON public.appointments TO service_role;
ALTER TABLE public.appointments ENABLE ROW LEVEL SECURITY;
CREATE INDEX appointments_staff_time_idx ON public.appointments(staff_id, starts_at);
CREATE INDEX appointments_service_idx ON public.appointments(service_id);
INSERT INTO public.services(id,name,description,category,duration_minutes,price_cents) VALUES
('10000000-0000-4000-8000-000000000001','Signature cut & finish','A personalized cut, relaxing wash, and a beautifully styled finish.','Hair',60,6500),
('10000000-0000-4000-8000-000000000002','Color refresh','Rich, dimensional color with a nourishing treatment and finish.','Color',90,12000),
('10000000-0000-4000-8000-000000000003','Blowout & styling','Effortless volume, polished waves, or your perfect sleek finish.','Hair',45,4500),
('10000000-0000-4000-8000-000000000004','Glow facial','A restorative facial tailored to leave your skin fresh and radiant.','Beauty',60,8500),
('10000000-0000-4000-8000-000000000005','Brow shape & tint','Thoughtful shaping and a custom tint to frame your face.','Beauty',30,3500);
INSERT INTO public.staff(id,name,title,initials) VALUES
('20000000-0000-4000-8000-000000000001','Emma Wilson','Senior stylist','EW'),
('20000000-0000-4000-8000-000000000002','Olivia Chen','Color specialist','OC'),
('20000000-0000-4000-8000-000000000003','Sofia Martinez','Beauty therapist','SM');
INSERT INTO public.staff_services SELECT st.id,se.id FROM public.staff st CROSS JOIN public.services se WHERE (st.initials IN ('EW','OC') AND se.category IN ('Hair','Color')) OR (st.initials='SM' AND se.category='Beauty');
INSERT INTO public.working_hours(staff_id,weekday) SELECT id,d FROM public.staff CROSS JOIN generate_series(1,6) d;
CREATE FUNCTION public.bookora_slots(p_service uuid,p_staff uuid,p_date date,p_exclude uuid DEFAULT NULL) RETURNS TABLE(slot timestamptz) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
SELECT (p_date::timestamp AT TIME ZONE 'UTC') + make_interval(mins => m) FROM public.services s JOIN public.staff_services ss ON ss.service_id=s.id JOIN public.working_hours w ON w.staff_id=ss.staff_id CROSS JOIN LATERAL generate_series(w.start_minute,w.end_minute-s.duration_minutes-s.buffer_minutes,15) m
WHERE s.id=p_service AND ss.staff_id=p_staff AND w.weekday=extract(dow FROM p_date) AND p_date >= (now() AT TIME ZONE 'UTC')::date AND p_date <= (now() AT TIME ZONE 'UTC')::date+60
AND ((p_date::timestamp AT TIME ZONE 'UTC') + make_interval(mins=>m)) > now()
AND (m+s.duration_minutes+s.buffer_minutes <= w.break_start OR m >= w.break_end)
AND NOT EXISTS(SELECT 1 FROM public.appointments a WHERE a.staff_id=p_staff AND a.status IN ('confirmed','pending') AND (p_exclude IS NULL OR a.id<>p_exclude) AND a.starts_at < ((p_date::timestamp AT TIME ZONE 'UTC') + make_interval(mins=>m+s.duration_minutes+s.buffer_minutes)) AND a.busy_until > ((p_date::timestamp AT TIME ZONE 'UTC') + make_interval(mins=>m))) ORDER BY m;
$$;
REVOKE ALL ON FUNCTION public.bookora_slots(uuid,uuid,date,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.bookora_slots(uuid,uuid,date,uuid) TO service_role;
CREATE FUNCTION public.bookora_booking(p_action text,p_service uuid DEFAULT NULL,p_staff uuid DEFAULT NULL,p_start timestamptz DEFAULT NULL,p_name text DEFAULT '',p_email text DEFAULT '',p_phone text DEFAULT '',p_notes text DEFAULT '',p_reference text DEFAULT '') RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE a public.appointments; s public.services; result jsonb;
BEGIN
IF p_action NOT IN ('create','lookup','cancel','reschedule') THEN RAISE EXCEPTION 'Invalid action'; END IF;
IF p_action <> 'create' THEN
SELECT * INTO a FROM public.appointments WHERE reference=upper(trim(p_reference)) AND customer_email=lower(trim(p_email)) FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'Booking not found. Check your reference and email.'; END IF;
IF p_action IN ('cancel','reschedule') AND (a.status<>'confirmed' OR a.starts_at <= now()) THEN RAISE EXCEPTION 'This appointment can no longer be changed.'; END IF;
IF p_action='cancel' THEN UPDATE public.appointments SET status='cancelled' WHERE id=a.id RETURNING * INTO a; END IF;
END IF;
IF p_action IN ('create','reschedule') THEN
IF p_action='reschedule' THEN p_service:=a.service_id; p_staff:=a.staff_id; END IF;
PERFORM pg_advisory_xact_lock(hashtextextended(p_staff::text,0));
SELECT * INTO s FROM public.services WHERE id=p_service;
IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM public.bookora_slots(p_service,p_staff,(p_start AT TIME ZONE 'UTC')::date,CASE WHEN p_action='reschedule' THEN a.id ELSE NULL END) WHERE slot=p_start) THEN RAISE EXCEPTION 'This time is no longer available. Please choose another.'; END IF;
IF p_action='create' THEN
IF length(trim(p_name)) NOT BETWEEN 2 AND 100 OR length(p_email)>254 OR p_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' OR length(trim(p_phone)) NOT BETWEEN 5 AND 30 OR length(p_notes)>2000 THEN RAISE EXCEPTION 'Please check your contact details.'; END IF;
INSERT INTO public.appointments(service_id,staff_id,starts_at,ends_at,busy_until,customer_name,customer_email,customer_phone,notes,price_cents) VALUES(p_service,p_staff,p_start,p_start+make_interval(mins=>s.duration_minutes),p_start+make_interval(mins=>s.duration_minutes+s.buffer_minutes),trim(p_name),lower(trim(p_email)),trim(p_phone),p_notes,s.price_cents) RETURNING * INTO a;
ELSE UPDATE public.appointments SET starts_at=p_start,ends_at=p_start+make_interval(mins=>s.duration_minutes),busy_until=p_start+make_interval(mins=>s.duration_minutes+s.buffer_minutes) WHERE id=a.id RETURNING * INTO a;
END IF;
END IF;
SELECT jsonb_build_object('reference',a.reference,'service_id',a.service_id,'staff_id',a.staff_id,'service',se.name,'staff',st.name,'starts_at',a.starts_at,'ends_at',a.ends_at,'customer_name',a.customer_name,'customer_email',a.customer_email,'price_cents',a.price_cents,'status',a.status) INTO result FROM public.services se CROSS JOIN public.staff st WHERE se.id=a.service_id AND st.id=a.staff_id;
RETURN result;
END;
$$;
REVOKE ALL ON FUNCTION public.bookora_booking(text,uuid,uuid,timestamptz,text,text,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.bookora_booking(text,uuid,uuid,timestamptz,text,text,text,text,text) TO service_role;