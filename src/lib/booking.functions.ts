import { createServerFn } from '@tanstack/react-start';
import { createClient } from '@supabase/supabase-js';
import { z } from 'zod';
import type { Database } from '@/integrations/supabase/types';
import { bookingInput, type Booking } from './booking';
export const getCatalog = createServerFn({method:'GET'}).handler(async()=>{
 const url=process.env['SUPABASE_URL']; const key=process.env['SUPABASE_PUBLISHABLE_KEY'];
 if(!url||!key) throw new Error('Booking is temporarily unavailable.');
 const client=createClient<Database>(url,key,{auth:{persistSession:false,autoRefreshToken:false},global:{fetch:(input,init)=>{const h=new Headers(init?.headers);if(key.startsWith('sb_') && h.get('Authorization')===`Bearer ${key}`)h.delete('Authorization');h.set('apikey',key);return fetch(input,{...init,headers:h});}}});
 const [services,staff,assignments]=await Promise.all([client.from('services').select('*').order('price_cents').limit(50),client.from('staff').select('*').order('name').limit(50),client.from('staff_services').select('*').limit(500)]);
 if(services.error||staff.error||assignments.error) throw new Error('The salon catalog could not be loaded.');
 return {services:services.data??[],staff:staff.data??[],assignments:assignments.data??[]};
});
export const getSlots=createServerFn({method:'POST'}).inputValidator(z.object({service:z.string().uuid(),staff:z.string().uuid(),date:z.string().regex(/^\d{4}-\d{2}-\d{2}$/)})).handler(async({data})=>{
 // Privileged capability returns only free times, never appointment or customer rows.
 const {supabaseAdmin}=await import('@/integrations/supabase/client.server');
 const r=await supabaseAdmin.rpc('bookora_slots',{p_service:data.service,p_staff:data.staff,p_date:data.date});
 if(r.error)throw new Error('Available times could not be loaded.'); return r.data.map(v=>v.slot);
});
export const bookingAction=createServerFn({method:'POST'}).inputValidator(bookingInput).handler(async({data})=>{
 // A high-entropy reference plus matching email authorizes access to one booking.
 // Creation is a public capability; the database validates inputs and atomically checks conflicts.
 const {supabaseAdmin}=await import('@/integrations/supabase/client.server');
 const r=await supabaseAdmin.rpc('bookora_booking',{p_action:data.action,p_email:data.email,p_name:data.name,p_phone:data.phone,p_notes:data.notes,p_reference:data.reference,...(data.service?{p_service:data.service}:{}),...(data.staff?{p_staff:data.staff}:{}),...(data.start?{p_start:data.start}:{})});
 if(r.error) { const safe=['Booking not found','This appointment can no longer','This time is no longer','Please check your contact'];throw new Error(safe.some(s=>r.error.message.startsWith(s))?r.error.message:'Your booking could not be saved. Please try again.'); }
 return r.data as unknown as Booking;
});
