import {describe,it,expect} from 'vitest';
import {bookingInput,overlaps} from '@/lib/booking';
describe('Booking rules',()=>{
 it('rejects overlapping appointments',()=>expect(overlaps(540,615,600,660)).toBe(true));
 it('allows adjacent appointments after the occupied buffer',()=>expect(overlaps(615,690,540,615)).toBe(false));
 it('requires a private reference for lookup',()=>expect(bookingInput.safeParse({action:'lookup',email:'guest@example.com',reference:'ABC'}).success).toBe(false));
 it('requires contact details and a selected time to create',()=>expect(bookingInput.safeParse({action:'create',email:'guest@example.com'}).success).toBe(false));
});
