import { createFileRoute } from '@tanstack/react-router';
import { queryOptions, useSuspenseQuery } from '@tanstack/react-query';
import { getCatalog } from '@/lib/booking.functions';
import { BookingExperience } from '@/components/booking-experience';

const catalogOptions=queryOptions({queryKey:['salon-catalog'],queryFn:()=>getCatalog(),staleTime:60000});
export const Route=createFileRoute('/')({
 loader:({context})=>context.queryClient.ensureQueryData(catalogOptions),
 head:()=>({meta:[{title:'Studio Bloom appointments | Bookora'},{name:'description',content:'Book your next cut, color, or beauty appointment at Studio Bloom. Choose your specialist and find a time with Bookora.'},{property:'og:title',content:'Studio Bloom appointments | Bookora'},{property:'og:description',content:'Make time for you. Book and manage your Studio Bloom salon appointment with Bookora.'},{property:'og:type',content:'website'},{name:'twitter:card',content:'summary_large_image'}]}),
 component:Index,
});
function Index(){const {data}=useSuspenseQuery(catalogOptions);return <BookingExperience catalog={data}/>;}
