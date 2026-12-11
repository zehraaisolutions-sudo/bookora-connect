import {describe,it,expect} from 'vitest';
import {bookingInput,overlaps} from '@/lib/booking';
describe('Booking rules',()=>{
 it('rejects overlapping appointments',()=>expect(overlaps(540,615,600,660)).toBe(true));
 it('allows adjacent appointments after the occupied buffer',()=>expect(overlaps(615,690,540,615)).toBe(false));
 it('requires a private reference for lookup',()=>expect(bookingInput.safeParse({action:'lookup',email:'guest@example.com',reference:'ABC'}).success).toBe(false));
 it('requires contact details and a selected time to create',()=>expect(bookingInput.safeParse({action:'create',email:'guest@example.com'}).success).toBe(false));
 it('accepts offset timestamps returned by availability',()=>expect(bookingInput.safeParse({action:'create',service:'10000000-0000-4000-8000-000000000001',staff:'20000000-0000-4000-8000-000000000001',start:'2026-12-10T09:00:00+00:00',name:'QA Guest',email:'guest@example.com',phone:'2125550199'}).success).toBe(true));
});
