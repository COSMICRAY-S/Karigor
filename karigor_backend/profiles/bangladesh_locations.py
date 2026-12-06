"""Canonical Bangladesh administrative locations (Divisions, Districts, Upazilas) and reverse geocoding."""

from __future__ import annotations

import json
import urllib.error
import urllib.parse
import urllib.request
from typing import Any

from rest_framework.exceptions import ValidationError

from core.utils import haversine_km


class ReverseGeocodeError(Exception):
    """Raised when reverse geocoding fails due to invalid input or external service error."""

    def __init__(self, message: str, *, code: str = 'reverse_geocode_failed', status_code: int = 503):
        super().__init__(message)
        self.code = code
        self.status_code = status_code


# All 8 Divisions -> All 64 Districts -> Official Upazilas / Metro Thanas (with EN/BN names + district centroids)
BANGLADESH_DIVISIONS: list[dict[str, Any]] = [
    {
        'name_en': 'Dhaka',
        'name_bn': 'ঢাকা',
        'districts': [
            {
                'name_en': 'Dhaka',
                'name_bn': 'ঢাকা',
                'lat': 23.8103,
                'lng': 90.4125,
                'upazilas': [
                    'Dhamrai', 'Dohar', 'Keraniganj', 'Nawabganj', 'Savar',
                    'Adabor', 'Badda', 'Banani', 'Bangshal', 'Bhashantek', 'Bimanbandar',
                    'Cantonment', 'Chalkbazar', 'Dakshin Khan', 'Darus Salam', 'Demra',
                    'Dhanmondi', 'Gendaria', 'Gulshan', 'Hazaribagh', 'Jatrabari',
                    'Kadamtali', 'Kafrul', 'Kalabagan', 'Kamrangirchar', 'Khilgaon',
                    'Khilkhet', 'Kotwali', 'Lalbagh', 'Mirpur', 'Mohammadpur',
                    'Motijheel', 'Mugda', 'New Market', 'Pallabi', 'Paltan',
                    'Ramna', 'Rampura', 'Sabujbagh', 'Shah Ali', 'Shahbagh',
                    'Shahjahanpur', 'Sher-e-Bangla Nagar', 'Shyampur', 'Sutrapur',
                    'Tejgaon', 'Turag', 'Uttar Khan', 'Uttara', 'Vatara', 'Wari',
                ],
            },
            {
                'name_en': 'Faridpur',
                'name_bn': 'ফরিদপুর',
                'lat': 23.6070,
                'lng': 89.8429,
                'upazilas': [
                    'Alfadanga', 'Bhanga', 'Boalmari', 'Charbhadrasan', 'Faridpur Sadar',
                    'Madhukhali', 'Nagarkanda', 'Sadarpur', 'Saltha',
                ],
            },
            {
                'name_en': 'Gazipur',
                'name_bn': 'গাজীপুর',
                'lat': 24.0023,
                'lng': 90.4264,
                'upazilas': ['Gazipur Sadar', 'Kaliakair', 'Kaliganj', 'Kapasia', 'Sreepur', 'Tongi'],
            },
            {
                'name_en': 'Gopalganj',
                'name_bn': 'গোপালগঞ্জ',
                'lat': 23.0051,
                'lng': 89.8266,
                'upazilas': ['Gopalganj Sadar', 'Kashiani', 'Kotalipara', 'Muksudpur', 'Tungipara'],
            },
            {
                'name_en': 'Kishoreganj',
                'name_bn': 'কিশোরগঞ্জ',
                'lat': 24.4449,
                'lng': 90.7766,
                'upazilas': [
                    'Austagram', 'Bajitpur', 'Bhairab', 'Hossainpur', 'Itna',
                    'Karimganj', 'Katiadi', 'Kishoreganj Sadar', 'Kuliarchar',
                    'Mithamain', 'Nikli', 'Pakundia', 'Tarail',
                ],
            },
            {
                'name_en': 'Madaripur',
                'name_bn': 'মাদারীপুর',
                'lat': 23.1641,
                'lng': 90.1897,
                'upazilas': ['Kalkini', 'Madaripur Sadar', 'Rajoir', 'Shibchar', 'Dasar'],
            },
            {
                'name_en': 'Manikganj',
                'name_bn': 'মানিকগঞ্জ',
                'lat': 23.8617,
                'lng': 90.0003,
                'upazilas': [
                    'Daulatpur', 'Ghior', 'Harirampur', 'Manikganj Sadar',
                    'Saturia', 'Shivalaya', 'Singair',
                ],
            },
            {
                'name_en': 'Munshiganj',
                'name_bn': 'মুন্সীগঞ্জ',
                'lat': 23.5422,
                'lng': 90.5305,
                'upazilas': [
                    'Gazaria', 'Lohajang', 'Munshiganj Sadar', 'Sirajdikhan',
                    'Sreenagar', 'Tongibari',
                ],
            },
            {
                'name_en': 'Narayanganj',
                'name_bn': 'নারায়ণগঞ্জ',
                'lat': 23.6238,
                'lng': 90.5000,
                'upazilas': [
                    'Araihazar', 'Bandar', 'Narayanganj Sadar', 'Rupganj',
                    'Sonargaon', 'Siddhirganj', 'Fatullah',
                ],
            },
            {
                'name_en': 'Narsingdi',
                'name_bn': 'নরসিংদী',
                'lat': 23.9322,
                'lng': 90.7154,
                'upazilas': ['Belabo', 'Monohardi', 'Narsingdi Sadar', 'Palash', 'Raipura', 'Shibpur'],
            },
            {
                'name_en': 'Rajbari',
                'name_bn': 'রাজবাড়ী',
                'lat': 23.7574,
                'lng': 89.6445,
                'upazilas': ['Baliakandi', 'Goalandaghat', 'Kalukhali', 'Pangsha', 'Rajbari Sadar'],
            },
            {
                'name_en': 'Shariatpur',
                'name_bn': 'শরীয়তপুর',
                'lat': 23.2423,
                'lng': 90.4348,
                'upazilas': [
                    'Bhedarganj', 'Damudya', 'Gosairhat', 'Naria',
                    'Shariatpur Sadar', 'Zajira',
                ],
            },
            {
                'name_en': 'Tangail',
                'name_bn': 'টাঙ্গাইল',
                'lat': 24.2513,
                'lng': 89.9167,
                'upazilas': [
                    'Basail', 'Bhuapur', 'Delduar', 'Dhanbari', 'Ghatail',
                    'Gopalpur', 'Kalihati', 'Madhupur', 'Mirzapur', 'Nagarpur',
                    'Sakhipur', 'Tangail Sadar',
                ],
            },
        ],
    },
    {
        'name_en': 'Chattogram',
        'name_bn': 'চট্টগ্রাম',
        'districts': [
            {
                'name_en': 'Bandarban',
                'name_bn': 'বান্দরবান',
                'lat': 22.1953,
                'lng': 92.2184,
                'upazilas': [
                    'Ali Kadam', 'Bandarban Sadar', 'Lama', 'Naikhongchhari',
                    'Rowangchhari', 'Ruma', 'Thanchi',
                ],
            },
            {
                'name_en': 'Brahmanbaria',
                'name_bn': 'ব্রাহ্মণবাড়িয়া',
                'lat': 23.9571,
                'lng': 91.1119,
                'upazilas': [
                    'Akhaura', 'Ashuganj', 'Bancharampur', 'Bijoynagar',
                    'Brahmanbaria Sadar', 'Kasba', 'Nabinagar', 'Nasirnagar', 'Sarail',
                ],
            },
            {
                'name_en': 'Chandpur',
                'name_bn': 'চাঁদপুর',
                'lat': 23.2333,
                'lng': 90.6713,
                'upazilas': [
                    'Chandpur Sadar', 'Faridganj', 'Haimchar', 'Haziganj',
                    'Kachua', 'Matlab Dakshin', 'Matlab Uttar', 'Shahrasti',
                ],
            },
            {
                'name_en': 'Chattogram',
                'name_bn': 'চট্টগ্রাম',
                'lat': 22.3569,
                'lng': 91.7832,
                'upazilas': [
                    'Anwara', 'Banshkhali', 'Boalkhali', 'Chandanaish', 'Fatikchhari',
                    'Hathazari', 'Karnaphuli', 'Lohagara', 'Mirsharai', 'Patiya',
                    'Rangunia', 'Raozan', 'Sandwip', 'Satkania', 'Sitakunda',
                    'Agrabad', 'Bakalia', 'Bayazid Bostami', 'Chandgaon', 'Chawkbazar',
                    'Double Mooring', 'Halishahar', 'Khulshi', 'Kotwali', 'Pahartali',
                    'Panchlaish', 'Patenga',
                ],
            },
            {
                'name_en': 'Comilla',
                'name_bn': 'কুমিল্লা',
                'lat': 23.4607,
                'lng': 91.1809,
                'upazilas': [
                    'Barura', 'Brahmanpara', 'Burichang', 'Chandina', 'Chauddagram',
                    'Comilla Adarsha Sadar', 'Comilla Sadar Dakshin', 'Daudkandi',
                    'Debidwar', 'Homna', 'Laksam', 'Lalmai', 'Meghna', 'Monohargonj',
                    'Muradnagar', 'Nangalkot', 'Titas',
                ],
            },
            {
                'name_en': "Cox's Bazar",
                'name_bn': 'কক্সবাজার',
                'lat': 21.4272,
                'lng': 92.0058,
                'upazilas': [
                    'Chakaria', "Cox's Bazar Sadar", 'Eidgaon', 'Kutubdia',
                    'Maheshkhali', 'Pekua', 'Ramu', 'Teknaf', 'Ukhia',
                ],
            },
            {
                'name_en': 'Feni',
                'name_bn': 'ফেনী',
                'lat': 23.0159,
                'lng': 91.3976,
                'upazilas': ['Chhagalnaiya', 'Daganbhuiyan', 'Feni Sadar', 'Fulgazi', 'Parshuram', 'Sonagazi'],
            },
            {
                'name_en': 'Khagrachhari',
                'name_bn': 'খাগড়াছড়ি',
                'lat': 23.1193,
                'lng': 91.9847,
                'upazilas': [
                    'Dighinala', 'Guimara', 'Khagrachhari Sadar', 'Lakshmichhari',
                    'Mahalchhari', 'Manikchhari', 'Matiranga', 'Panchhari', 'Ramgarh',
                ],
            },
            {
                'name_en': 'Lakshmipur',
                'name_bn': 'লক্ষ্মীপুর',
                'lat': 22.9447,
                'lng': 90.8282,
                'upazilas': ['Kamalnagar', 'Lakshmipur Sadar', 'Raipur', 'Ramganj', 'Ramgati'],
            },
            {
                'name_en': 'Noakhali',
                'name_bn': 'নোয়াখালী',
                'lat': 22.8724,
                'lng': 91.0973,
                'upazilas': [
                    'Begumganj', 'Chatkhil', 'Companiganj', 'Hatiya', 'Kabirhat',
                    'Noakhali Sadar', 'Senbagh', 'Sonaimuri', 'Subarnachar',
                ],
            },
            {
                'name_en': 'Rangamati',
                'name_bn': 'রাঙ্গামাটি',
                'lat': 22.7324,
                'lng': 92.2985,
                'upazilas': [
                    'Bagaichhari', 'Barkal', 'Belaichhari', 'Juraichhari', 'Kaptai',
                    'Kawkhali', 'Langadu', 'Naniarchar', 'Rajasthali', 'Rangamati Sadar',
                ],
            },
        ],
    },
    {
        'name_en': 'Rajshahi',
        'name_bn': 'রাজশাহী',
        'districts': [
            {
                'name_en': 'Bogura',
                'name_bn': 'বগুড়া',
                'lat': 24.8481,
                'lng': 89.3730,
                'upazilas': [
                    'Adamdighi', 'Bogura Sadar', 'Dhunat', 'Dhupchanchia', 'Gabtali',
                    'Kahaloo', 'Nandigram', 'Sariakandi', 'Shajahanpur', 'Sherpur',
                    'Shibganj', 'Sonatala',
                ],
            },
            {
                'name_en': 'Chapainawabganj',
                'name_bn': 'চাঁপাইনবাবগঞ্জ',
                'lat': 24.5965,
                'lng': 88.2775,
                'upazilas': ['Bholahat', 'Chapainawabganj Sadar', 'Gomastapur', 'Nachole', 'Shibganj'],
            },
            {
                'name_en': 'Joypurhat',
                'name_bn': 'জয়পুরহাট',
                'lat': 25.0968,
                'lng': 89.0227,
                'upazilas': ['Akkelpur', 'Joypurhat Sadar', 'Kalai', 'Khetlal', 'Panchbibi'],
            },
            {
                'name_en': 'Naogaon',
                'name_bn': 'নওগাঁ',
                'lat': 24.7936,
                'lng': 88.9318,
                'upazilas': [
                    'Atrai', 'Badalgachhi', 'Dhamoirhat', 'Manda', 'Mohadevpur',
                    'Naogaon Sadar', 'Niamatpur', 'Patnitala', 'Porsha', 'Raninagar', 'Sapahar',
                ],
            },
            {
                'name_en': 'Natore',
                'name_bn': 'নাটোর',
                'lat': 24.4206,
                'lng': 89.0003,
                'upazilas': [
                    'Bagatipara', 'Baraigram', 'Gurudaspur', 'Lalpur',
                    'Naldanga', 'Natore Sadar', 'Singra',
                ],
            },
            {
                'name_en': 'Pabna',
                'name_bn': 'পাবনা',
                'lat': 24.0064,
                'lng': 89.2372,
                'upazilas': [
                    'Atgharia', 'Bera', 'Bhangura', 'Chatmohar', 'Faridpur',
                    'Ishwardi', 'Pabna Sadar', 'Santhia', 'Sujanagar',
                ],
            },
            {
                'name_en': 'Rajshahi',
                'name_bn': 'রাজশাহী',
                'lat': 24.3745,
                'lng': 88.6042,
                'upazilas': [
                    'Bagha', 'Bagmara', 'Charghat', 'Durgapur', 'Godagari',
                    'Mohanpur', 'Paba', 'Puthia', 'Tanore',
                    'Boalia', 'Motihar', 'Rajpara', 'Shah Makhdum',
                ],
            },
            {
                'name_en': 'Sirajganj',
                'name_bn': 'সিরাজগঞ্জ',
                'lat': 24.4534,
                'lng': 89.7007,
                'upazilas': [
                    'Belkuchi', 'Chauhali', 'Kamarkhanda', 'Kazipur', 'Raiganj',
                    'Shahjadpur', 'Sirajganj Sadar', 'Tarash', 'Ullahpara',
                ],
            },
        ],
    },
    {
        'name_en': 'Khulna',
        'name_bn': 'খুলনা',
        'districts': [
            {
                'name_en': 'Bagerhat',
                'name_bn': 'বাগেরহাট',
                'lat': 22.6516,
                'lng': 89.7859,
                'upazilas': [
                    'Bagerhat Sadar', 'Chitalmari', 'Fakirhat', 'Kachua', 'Mollahat',
                    'Mongla', 'Morrelganj', 'Rampal', 'Sarankhola',
                ],
            },
            {
                'name_en': 'Chuadanga',
                'name_bn': 'চুয়াডাঙ্গা',
                'lat': 23.6402,
                'lng': 88.8418,
                'upazilas': ['Alamdanga', 'Chuadanga Sadar', 'Damurhuda', 'Jibannagar'],
            },
            {
                'name_en': 'Jashore',
                'name_bn': 'যশোর',
                'lat': 23.1634,
                'lng': 89.2182,
                'upazilas': [
                    'Abhaynagar', 'Bagherpara', 'Chaugachha', 'Jashore Sadar',
                    'Jhikargachha', 'Keshabpur', 'Manirampur', 'Sharsha',
                ],
            },
            {
                'name_en': 'Jhenaidah',
                'name_bn': 'ঝিনাইদহ',
                'lat': 23.5450,
                'lng': 89.1726,
                'upazilas': [
                    'Harinakunda', 'Jhenaidah Sadar', 'Kaliganj',
                    'Kotchandpur', 'Maheshpur', 'Shailkupa',
                ],
            },
            {
                'name_en': 'Khulna',
                'name_bn': 'খুলনা',
                'lat': 22.8456,
                'lng': 89.5403,
                'upazilas': [
                    'Batiaghata', 'Dacope', 'Dighalia', 'Dumuria', 'Koyra',
                    'Paikgachha', 'Phultala', 'Rupsha', 'Terokhada',
                    'Daulatpur', 'Khalishpur', 'Khan Jahan Ali', 'Sonadanga',
                ],
            },
            {
                'name_en': 'Kushtia',
                'name_bn': 'কুষ্টিয়া',
                'lat': 23.9013,
                'lng': 89.1205,
                'upazilas': ['Bheramara', 'Daulatpur', 'Khoksa', 'Kumarkhali', 'Kushtia Sadar', 'Mirpur'],
            },
            {
                'name_en': 'Magura',
                'name_bn': 'মাগুরা',
                'lat': 23.4873,
                'lng': 89.4199,
                'upazilas': ['Magura Sadar', 'Mohammadpur', 'Shalikha', 'Sreepur'],
            },
            {
                'name_en': 'Meherpur',
                'name_bn': 'মেহেরপুর',
                'lat': 23.7622,
                'lng': 88.6318,
                'upazilas': ['Gangni', 'Meherpur Sadar', 'Mujibnagar'],
            },
            {
                'name_en': 'Narail',
                'name_bn': 'নড়াইল',
                'lat': 23.1725,
                'lng': 89.5127,
                'upazilas': ['Kalia', 'Lohagara', 'Narail Sadar'],
            },
            {
                'name_en': 'Satkhira',
                'name_bn': 'সাতক্ষীরা',
                'lat': 22.7185,
                'lng': 89.0705,
                'upazilas': [
                    'Assasuni', 'Debhata', 'Kalaroa', 'Kaliganj',
                    'Satkhira Sadar', 'Shyamnagar', 'Tala',
                ],
            },
        ],
    },
    {
        'name_en': 'Barishal',
        'name_bn': 'বরিশাল',
        'districts': [
            {
                'name_en': 'Barguna',
                'name_bn': 'বরগুনা',
                'lat': 22.1592,
                'lng': 90.1257,
                'upazilas': ['Amtali', 'Bamna', 'Barguna Sadar', 'Betagi', 'Patharghata', 'Taltali'],
            },
            {
                'name_en': 'Barishal',
                'name_bn': 'বরিশাল',
                'lat': 22.7010,
                'lng': 90.3535,
                'upazilas': [
                    'Agailjhara', 'Babuganj', 'Bakerganj', 'Banaripara',
                    'Barishal Sadar', 'Gaurnadi', 'Hizla', 'Mehendiganj', 'Muladi', 'Wazirpur',
                ],
            },
            {
                'name_en': 'Bhola',
                'name_bn': 'ভোলা',
                'lat': 22.6859,
                'lng': 90.6482,
                'upazilas': [
                    'Bhola Sadar', 'Borhanuddin', 'Char Fasson', 'Daulatkhan',
                    'Lalmohan', 'Manpura', 'Tazumuddin',
                ],
            },
            {
                'name_en': 'Jhalokati',
                'name_bn': 'ঝালকাঠি',
                'lat': 22.6406,
                'lng': 90.1987,
                'upazilas': ['Jhalokati Sadar', 'Kathalia', 'Nalchity', 'Rajapur'],
            },
            {
                'name_en': 'Patuakhali',
                'name_bn': 'পটুয়াখালী',
                'lat': 22.3596,
                'lng': 90.3299,
                'upazilas': [
                    'Bauphal', 'Dashmina', 'Dumki', 'Galachipa',
                    'Kalapara', 'Mirzaganj', 'Patuakhali Sadar', 'Rangabali',
                ],
            },
            {
                'name_en': 'Pirojpur',
                'name_bn': 'পিরোজপুর',
                'lat': 22.5841,
                'lng': 89.9720,
                'upazilas': [
                    'Bhandaria', 'Indurkani', 'Kawkhali', 'Mathbaria',
                    'Nazirpur', 'Nesarabad', 'Pirojpur Sadar',
                ],
            },
        ],
    },
    {
        'name_en': 'Sylhet',
        'name_bn': 'সিলেট',
        'districts': [
            {
                'name_en': 'Habiganj',
                'name_bn': 'হবিগঞ্জ',
                'lat': 24.3749,
                'lng': 91.4155,
                'upazilas': [
                    'Ajmiriganj', 'Bahubal', 'Baniyachong', 'Chunarughat',
                    'Habiganj Sadar', 'Lakhai', 'Madhabpur', 'Nabiganj', 'Shayestaganj',
                ],
            },
            {
                'name_en': 'Moulvibazar',
                'name_bn': 'মৌলভীবাজার',
                'lat': 24.4829,
                'lng': 91.7774,
                'upazilas': [
                    'Barlekha', 'Juri', 'Kamalganj', 'Kulaura',
                    'Moulvibazar Sadar', 'Rajnagar', 'Sreemangal',
                ],
            },
            {
                'name_en': 'Sunamganj',
                'name_bn': 'সুনামগঞ্জ',
                'lat': 25.0658,
                'lng': 91.3950,
                'upazilas': [
                    'Bishwamvarpur', 'Chhatak', 'Derai', 'Dharamapasha', 'Dowarabazar',
                    'Jagannathpur', 'Jamalganj', 'Shalla', 'Sunamganj Sadar',
                    'Tahirpur', 'Dakshin Sunamganj', 'Madhyanagar',
                ],
            },
            {
                'name_en': 'Sylhet',
                'name_bn': 'সিলেট',
                'lat': 24.8949,
                'lng': 91.8687,
                'upazilas': [
                    'Balaganj', 'Beanibazar', 'Bishwanath', 'Companiganj', 'Dakshin Surma',
                    'Fenchuganj', 'Golapganj', 'Gowainghat', 'Jaintiapur',
                    'Kanaighat', 'Osmani Nagar', 'Sylhet Sadar', 'Zakiganj',
                ],
            },
        ],
    },
    {
        'name_en': 'Rangpur',
        'name_bn': 'রংপুর',
        'districts': [
            {
                'name_en': 'Dinajpur',
                'name_bn': 'দিনাজপুর',
                'lat': 25.6279,
                'lng': 88.6332,
                'upazilas': [
                    'Birampur', 'Birganj', 'Biral', 'Bochaganj', 'Chirirbandar',
                    'Dinajpur Sadar', 'Fulbari', 'Ghoraghat', 'Hakimpur', 'Kaharole',
                    'Khansama', 'Nawabganj', 'Parbatipur',
                ],
            },
            {
                'name_en': 'Gaibandha',
                'name_bn': 'গাইবান্ধা',
                'lat': 25.3288,
                'lng': 89.5281,
                'upazilas': [
                    'Fulchhari', 'Gaibandha Sadar', 'Gobindaganj', 'Palashbari',
                    'Sadullapur', 'Saghata', 'Sundarganj',
                ],
            },
            {
                'name_en': 'Kurigram',
                'name_bn': 'কুড়িগ্রাম',
                'lat': 25.8054,
                'lng': 89.6362,
                'upazilas': [
                    'Bhurungamari', 'Char Rajibpur', 'Chilmari', 'Kurigram Sadar',
                    'Nageshwari', 'Phulbari', 'Rajarhat', 'Raomari', 'Ulipur',
                ],
            },
            {
                'name_en': 'Lalmonirhat',
                'name_bn': 'লালমনিরহাট',
                'lat': 25.9923,
                'lng': 89.2847,
                'upazilas': ['Aditmari', 'Hatibandha', 'Kaliganj', 'Lalmonirhat Sadar', 'Patgram'],
            },
            {
                'name_en': 'Nilphamari',
                'name_bn': 'নীলফামারী',
                'lat': 25.9318,
                'lng': 88.8560,
                'upazilas': ['Dimla', 'Domar', 'Jaldhaka', 'Kishoreganj', 'Nilphamari Sadar', 'Saidpur'],
            },
            {
                'name_en': 'Panchagarh',
                'name_bn': 'পঞ্চগড়',
                'lat': 26.3411,
                'lng': 88.5542,
                'upazilas': ['Atwari', 'Boda', 'Debiganj', 'Panchagarh Sadar', 'Tetulia'],
            },
            {
                'name_en': 'Rangpur',
                'name_bn': 'রংপুর',
                'lat': 25.7439,
                'lng': 89.2752,
                'upazilas': [
                    'Badarganj', 'Gangachhara', 'Kaunia', 'Mithapukur',
                    'Pirgachha', 'Pirganj', 'Rangpur Sadar', 'Taraganj',
                ],
            },
            {
                'name_en': 'Thakurgaon',
                'name_bn': 'ঠাকুরগাঁও',
                'lat': 26.0337,
                'lng': 88.4617,
                'upazilas': ['Baliadangi', 'Haripur', 'Pirganj', 'Ranisankail', 'Thakurgaon Sadar'],
            },
        ],
    },
    {
        'name_en': 'Mymensingh',
        'name_bn': 'ময়মনসিংহ',
        'districts': [
            {
                'name_en': 'Jamalpur',
                'name_bn': 'জামালপুর',
                'lat': 24.9375,
                'lng': 89.9378,
                'upazilas': [
                    'Bakshiganj', 'Dewanganj', 'Islampur', 'Jamalpur Sadar',
                    'Madarganj', 'Melandaha', 'Sarishabari',
                ],
            },
            {
                'name_en': 'Mymensingh',
                'name_bn': 'ময়মনসিংহ',
                'lat': 24.7471,
                'lng': 90.4203,
                'upazilas': [
                    'Bhaluka', 'Dhobaura', 'Fulbaria', 'Gaffargaon', 'Gauripur',
                    'Haluaghat', 'Ishwarganj', 'Muktagachha', 'Mymensingh Sadar',
                    'Nandail', 'Phulpur', 'Tarakanda', 'Trishal',
                ],
            },
            {
                'name_en': 'Netrokona',
                'name_bn': 'নেত্রকোণা',
                'lat': 24.8709,
                'lng': 90.7279,
                'upazilas': [
                    'Atpara', 'Barhatta', 'Durgapur', 'Kalmakanda', 'Kendua',
                    'Khaliajuri', 'Madan', 'Mohanganj', 'Netrokona Sadar', 'Purbadhala',
                ],
            },
            {
                'name_en': 'Sherpur',
                'name_bn': 'শেরপুর',
                'lat': 25.0205,
                'lng': 90.0153,
                'upazilas': ['Jhenaigati', 'Nakla', 'Nalitabari', 'Sherpur Sadar', 'Sreebardi'],
            },
        ],
    },
]

DIVISION_ALIASES = {
    'chittagong': 'Chattogram',
    'barisal': 'Barishal',
    'dhaka': 'Dhaka',
    'rajshahi': 'Rajshahi',
    'khulna': 'Khulna',
    'sylhet': 'Sylhet',
    'rangpur': 'Rangpur',
    'mymensingh': 'Mymensingh',
}

DISTRICT_ALIASES = {
    'chittagong': 'Chattogram',
    'cumilla': 'Comilla',
    'bogra': 'Bogura',
    'jessore': 'Jashore',
    'barisal': 'Barishal',
    'coxs bazar': "Cox's Bazar",
    'coxsbazar': "Cox's Bazar",
    'nawabganj': 'Chapainawabganj',
    'chapai nawabganj': 'Chapainawabganj',
    'netrakona': 'Netrokona',
}


def _clean_key(val: str) -> str:
    return val.replace('Division', '').replace('District', '').replace('Zila', '').replace('বিভাগ', '').replace('জেলা', '').strip().lower()


def find_division(raw: str) -> dict[str, Any] | None:
    needle = _clean_key(raw)
    if not needle:
        return None
    if needle in DIVISION_ALIASES:
        needle = DIVISION_ALIASES[needle].lower()
    for div in BANGLADESH_DIVISIONS:
        if div['name_en'].lower() == needle or div['name_bn'] == raw.strip():
            return div
    return None


def find_district(raw: str, division_obj: dict[str, Any] | None = None) -> tuple[dict[str, Any] | None, dict[str, Any] | None]:
    needle = _clean_key(raw)
    if not needle:
        return None, None
    if needle in DISTRICT_ALIASES:
        needle = DISTRICT_ALIASES[needle].lower()
    divisions = [division_obj] if division_obj else BANGLADESH_DIVISIONS
    for div in divisions:
        for dist in div['districts']:
            if dist['name_en'].lower() == needle or dist['name_bn'] == raw.strip():
                return div, dist
    return None, None


def find_upazila(raw: str, district_obj: dict[str, Any] | None) -> str | None:
    if not raw or not raw.strip() or not district_obj:
        return None
    cleaned = (
        raw.strip()
        .replace('Upazila', '')
        .replace('Thana', '')
        .replace('Sadar', 'Sadar')
        .strip()
        .lower()
    )
    for up in district_obj['upazilas']:
        if up.lower() == cleaned or up.lower() == raw.strip().lower():
            return up
    return None


def normalize_admin_location(
    *,
    division: str = '',
    district: str = '',
    upazila: str = '',
    allow_unknown_division_if_empty: bool = True,
) -> tuple[str, str, str]:
    """Validate and canonicalize Bangladesh Division/District/Upazila hierarchy."""
    div_raw = (division or '').strip()
    dist_raw = (district or '').strip()
    up_raw = (upazila or '').strip()

    if not div_raw and not dist_raw and not up_raw:
        if allow_unknown_division_if_empty:
            return '', '', ''

    div_obj = None
    if div_raw:
        div_obj = find_division(div_raw)
        if div_obj is None:
            raise ValidationError({'division': f'Invalid Bangladesh division: {div_raw}'})

    dist_obj = None
    if dist_raw:
        matched_div, dist_obj = find_district(dist_raw, div_obj)
        if dist_obj is None:
            if div_obj:
                raise ValidationError(
                    {'district': f'"{dist_raw}" does not belong to {div_obj["name_en"]} division.'}
                )
            raise ValidationError({'district': f'Invalid Bangladesh district: {dist_raw}'})
        div_obj = matched_div

    resolved_up = ''
    if up_raw:
        if dist_obj is None:
            raise ValidationError({'district': 'District is required when specifying an upazila.'})
        matched_up = find_upazila(up_raw, dist_obj)
        if matched_up is None:
            raise ValidationError(
                {'upazila': f'"{up_raw}" is not a recognized upazila/thana of {dist_obj["name_en"]}.'}
            )
        resolved_up = matched_up

    return (
        div_obj['name_en'] if div_obj else '',
        dist_obj['name_en'] if dist_obj else '',
        resolved_up,
    )


def get_administrative_tree(*, division: str = '', district: str = '') -> dict[str, Any]:
    """Return structured Bangladesh administrative hierarchy for API clients."""
    if district.strip():
        div_obj = find_division(division) if division.strip() else None
        matched_div, dist_obj = find_district(district, div_obj)
        if not dist_obj:
            raise ValidationError({'district': f'Unknown district: {district}'})
        return {
            'division': matched_div['name_en'],
            'district': dist_obj['name_en'],
            'district_bn': dist_obj['name_bn'],
            'upazilas': dist_obj['upazilas'],
        }

    if division.strip():
        div_obj = find_division(division)
        if not div_obj:
            raise ValidationError({'division': f'Unknown division: {division}'})
        return {
            'division': div_obj['name_en'],
            'division_bn': div_obj['name_bn'],
            'districts': [
                {
                    'name_en': d['name_en'],
                    'name_bn': d['name_bn'],
                    'upazilas': d['upazilas'],
                }
                for d in div_obj['districts']
            ],
        }

    return {
        'country': 'Bangladesh',
        'divisions': [
            {
                'name_en': div['name_en'],
                'name_bn': div['name_bn'],
                'districts': [
                    {
                        'name_en': d['name_en'],
                        'name_bn': d['name_bn'],
                        'upazilas': d['upazilas'],
                    }
                    for d in div['districts']
                ],
            }
            for div in BANGLADESH_DIVISIONS
        ],
    }


def _match_nearest_district(lat: float, lng: float) -> tuple[dict[str, Any], dict[str, Any], float]:
    best = None
    best_dist = float('inf')
    for div in BANGLADESH_DIVISIONS:
        for dist in div['districts']:
            d = haversine_km(lat, lng, dist['lat'], dist['lng'])
            if d < best_dist:
                best_dist = d
                best = (div, dist, d)
    assert best is not None
    return best


def fetch_nominatim_reverse(lat: float, lng: float) -> dict[str, Any]:
    """Fetch reverse geocoded JSON from OpenStreetMap Nominatim without API keys."""
    params = urllib.parse.urlencode(
        {
            'format': 'jsonv2',
            'lat': f'{lat:.6f}',
            'lon': f'{lng:.6f}',
            'addressdetails': 1,
            'accept-language': 'en',
        }
    )
    url = f'https://nominatim.openstreetmap.org/reverse?{params}'
    req = urllib.request.Request(
        url,
        headers={'User-Agent': 'KarigorKhoj/2.0 (Bangladesh Marketplace)'},
    )
    with urllib.request.urlopen(req, timeout=5) as resp:
        return json.loads(resp.read().decode('utf-8'))


def reverse_geocode_coordinates(lat: float, lng: float) -> dict[str, Any]:
    """Resolve GPS coordinates to Bangladesh Division/District/Upazila/Area with clean fallback."""
    if not (-90.0 <= lat <= 90.0) or not (-180.0 <= lng <= 180.0):
        raise ReverseGeocodeError(
            'Coordinates out of valid latitude/longitude bounds.',
            code='invalid_coordinates',
            status_code=400,
        )

    division_name = ''
    district_name = ''
    upazila_name = ''
    area_name = ''
    address_text = ''
    source = 'nominatim'

    try:
        payload = fetch_nominatim_reverse(lat, lng)
        addr = payload.get('address') or {}
        if not isinstance(addr, dict):
            addr = {}

        address_text = str(payload.get('display_name') or '').strip()
        raw_div = str(addr.get('state') or '')
        raw_dist = str(addr.get('state_district') or addr.get('city') or '')
        raw_up = str(
            addr.get('county')
            or addr.get('city_district')
            or addr.get('town')
            or addr.get('suburb')
            or ''
        )
        area_name = str(
            addr.get('neighbourhood')
            or addr.get('suburb')
            or addr.get('quarter')
            or addr.get('village')
            or addr.get('road')
            or ''
        ).strip()

        div_obj = find_division(raw_div)
        matched_div, dist_obj = find_district(raw_dist, div_obj)
        if dist_obj is None and raw_dist:
            matched_div, dist_obj = find_district(raw_dist, None)
        if div_obj is None and matched_div is not None:
            div_obj = matched_div

        if div_obj:
            division_name = div_obj['name_en']
        if dist_obj:
            district_name = dist_obj['name_en']
            matched_up = find_upazila(raw_up, dist_obj) or find_upazila(area_name, dist_obj)
            if matched_up:
                upazila_name = matched_up
        if not address_text and (area_name or district_name):
            address_text = ', '.join(p for p in [area_name, upazila_name, district_name] if p)

    except (urllib.error.URLError, TimeoutError, ValueError, OSError) as exc:
        # Clean fallback to nearest district only within Bangladesh bounds; otherwise raise structured error
        if 20.3 <= lat <= 26.7 and 88.0 <= lng <= 92.8:
            div_obj, dist_obj, _ = _match_nearest_district(lat, lng)
            division_name = div_obj['name_en']
            district_name = dist_obj['name_en']
            source = 'offline_centroid_fallback'
            address_text = f'{district_name}, {division_name}, Bangladesh'
        else:
            raise ReverseGeocodeError(
                'Reverse geocoding service is currently unavailable. Please select your location manually.',
                code='reverse_geocode_unavailable',
                status_code=503,
            ) from exc

    # If Nominatim succeeded inside Bangladesh without matching district centroid, enrich with nearest district
    if not district_name and (20.3 <= lat <= 26.7 and 88.0 <= lng <= 92.8):
        div_obj, dist_obj, _ = _match_nearest_district(lat, lng)
        division_name = division_name or div_obj['name_en']
        district_name = dist_obj['name_en']

    return {
        'latitude': round(lat, 6),
        'longitude': round(lng, 6),
        'division': division_name,
        'district': district_name,
        'upazila': upazila_name,
        'area': area_name,
        'city': district_name,
        'address': address_text,
        'display_name': address_text or ', '.join(
            p for p in [area_name, upazila_name, district_name, division_name] if p
        ),
        'source': source,
    }
