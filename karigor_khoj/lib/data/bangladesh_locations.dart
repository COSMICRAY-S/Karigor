/// Canonical Bangladesh Administrative Divisions, Districts, and Upazilas/Thanas.
/// Supports English/Bangla display while storing canonical administrative names.
class BdDistrict {
  final String nameEn;
  final String nameBn;
  final List<String> upazilas;

  const BdDistrict({
    required this.nameEn,
    required this.nameBn,
    required this.upazilas,
  });

  String label(bool isBengali) => isBengali ? nameBn : nameEn;
}

class BdDivision {
  final String nameEn;
  final String nameBn;
  final List<BdDistrict> districts;

  const BdDivision({
    required this.nameEn,
    required this.nameBn,
    required this.districts,
  });

  String label(bool isBengali) => isBengali ? nameBn : nameEn;
}

class BangladeshLocations {
  static const List<BdDivision> divisions = [
    BdDivision(
      nameEn: 'Dhaka',
      nameBn: 'ঢাকা',
      districts: [
        BdDistrict(
          nameEn: 'Dhaka',
          nameBn: 'ঢাকা',
          upazilas: [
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
        ),
        BdDistrict(
          nameEn: 'Faridpur',
          nameBn: 'ফরিদপুর',
          upazilas: [
            'Alfadanga', 'Bhanga', 'Boalmari', 'Charbhadrasan', 'Faridpur Sadar',
            'Madhukhali', 'Nagarkanda', 'Sadarpur', 'Saltha',
          ],
        ),
        BdDistrict(
          nameEn: 'Gazipur',
          nameBn: 'গাজীপুর',
          upazilas: ['Gazipur Sadar', 'Kaliakair', 'Kaliganj', 'Kapasia', 'Sreepur', 'Tongi'],
        ),
        BdDistrict(
          nameEn: 'Gopalganj',
          nameBn: 'গোপালগঞ্জ',
          upazilas: ['Gopalganj Sadar', 'Kashiani', 'Kotalipara', 'Muksudpur', 'Tungipara'],
        ),
        BdDistrict(
          nameEn: 'Kishoreganj',
          nameBn: 'কিশোরগঞ্জ',
          upazilas: [
            'Austagram', 'Bajitpur', 'Bhairab', 'Hossainpur', 'Itna',
            'Karimganj', 'Katiadi', 'Kishoreganj Sadar', 'Kuliarchar',
            'Mithamain', 'Nikli', 'Pakundia', 'Tarail',
          ],
        ),
        BdDistrict(
          nameEn: 'Madaripur',
          nameBn: 'মাদারীপুর',
          upazilas: ['Kalkini', 'Madaripur Sadar', 'Rajoir', 'Shibchar', 'Dasar'],
        ),
        BdDistrict(
          nameEn: 'Manikganj',
          nameBn: 'মানিকগঞ্জ',
          upazilas: [
            'Daulatpur', 'Ghior', 'Harirampur', 'Manikganj Sadar',
            'Saturia', 'Shivalaya', 'Singair',
          ],
        ),
        BdDistrict(
          nameEn: 'Munshiganj',
          nameBn: 'মুন্সীগঞ্জ',
          upazilas: [
            'Gazaria', 'Lohajang', 'Munshiganj Sadar', 'Sirajdikhan',
            'Sreenagar', 'Tongibari',
          ],
        ),
        BdDistrict(
          nameEn: 'Narayanganj',
          nameBn: 'নারায়ণগঞ্জ',
          upazilas: [
            'Araihazar', 'Bandar', 'Narayanganj Sadar', 'Rupganj',
            'Sonargaon', 'Siddhirganj', 'Fatullah',
          ],
        ),
        BdDistrict(
          nameEn: 'Narsingdi',
          nameBn: 'নরসিংদী',
          upazilas: ['Belabo', 'Monohardi', 'Narsingdi Sadar', 'Palash', 'Raipura', 'Shibpur'],
        ),
        BdDistrict(
          nameEn: 'Rajbari',
          nameBn: 'রাজবাড়ী',
          upazilas: ['Baliakandi', 'Goalandaghat', 'Kalukhali', 'Pangsha', 'Rajbari Sadar'],
        ),
        BdDistrict(
          nameEn: 'Shariatpur',
          nameBn: 'শরীয়তপুর',
          upazilas: [
            'Bhedarganj', 'Damudya', 'Gosairhat', 'Naria',
            'Shariatpur Sadar', 'Zajira',
          ],
        ),
        BdDistrict(
          nameEn: 'Tangail',
          nameBn: 'টাঙ্গাইল',
          upazilas: [
            'Basail', 'Bhuapur', 'Delduar', 'Dhanbari', 'Ghatail',
            'Gopalpur', 'Kalihati', 'Madhupur', 'Mirzapur', 'Nagarpur',
            'Sakhipur', 'Tangail Sadar',
          ],
        ),
      ],
    ),
    BdDivision(
      nameEn: 'Chattogram',
      nameBn: 'চট্টগ্রাম',
      districts: [
        BdDistrict(
          nameEn: 'Bandarban',
          nameBn: 'বান্দরবান',
          upazilas: [
            'Ali Kadam', 'Bandarban Sadar', 'Lama', 'Naikhongchhari',
            'Rowangchhari', 'Ruma', 'Thanchi',
          ],
        ),
        BdDistrict(
          nameEn: 'Brahmanbaria',
          nameBn: 'ব্রাহ্মণবাড়িয়া',
          upazilas: [
            'Akhaura', 'Ashuganj', 'Bancharampur', 'Bijoynagar',
            'Brahmanbaria Sadar', 'Kasba', 'Nabinagar', 'Nasirnagar', 'Sarail',
          ],
        ),
        BdDistrict(
          nameEn: 'Chandpur',
          nameBn: 'চাঁদপুর',
          upazilas: [
            'Chandpur Sadar', 'Faridganj', 'Haimchar', 'Haziganj',
            'Kachua', 'Matlab Dakshin', 'Matlab Uttar', 'Shahrasti',
          ],
        ),
        BdDistrict(
          nameEn: 'Chattogram',
          nameBn: 'চট্টগ্রাম',
          upazilas: [
            'Anwara', 'Banshkhali', 'Boalkhali', 'Chandanaish', 'Fatikchhari',
            'Hathazari', 'Karnaphuli', 'Lohagara', 'Mirsharai', 'Patiya',
            'Rangunia', 'Raozan', 'Sandwip', 'Satkania', 'Sitakunda',
            'Agrabad', 'Bakalia', 'Bayazid Bostami', 'Chandgaon', 'Chawkbazar',
            'Double Mooring', 'Halishahar', 'Khulshi', 'Kotwali', 'Pahartali',
            'Panchlaish', 'Patenga',
          ],
        ),
        BdDistrict(
          nameEn: 'Comilla',
          nameBn: 'কুমিল্লা',
          upazilas: [
            'Barura', 'Brahmanpara', 'Burichang', 'Chandina', 'Chauddagram',
            'Comilla Adarsha Sadar', 'Comilla Sadar Dakshin', 'Daudkandi',
            'Debidwar', 'Homna', 'Laksam', 'Lalmai', 'Meghna', 'Monohargonj',
            'Muradnagar', 'Nangalkot', 'Titas',
          ],
        ),
        BdDistrict(
          nameEn: "Cox's Bazar",
          nameBn: 'কক্সবাজার',
          upazilas: [
            'Chakaria', "Cox's Bazar Sadar", 'Eidgaon', 'Kutubdia',
            'Maheshkhali', 'Pekua', 'Ramu', 'Teknaf', 'Ukhia',
          ],
        ),
        BdDistrict(
          nameEn: 'Feni',
          nameBn: 'ফেনী',
          upazilas: ['Chhagalnaiya', 'Daganbhuiyan', 'Feni Sadar', 'Fulgazi', 'Parshuram', 'Sonagazi'],
        ),
        BdDistrict(
          nameEn: 'Khagrachhari',
          nameBn: 'খাগড়াছড়ি',
          upazilas: [
            'Dighinala', 'Guimara', 'Khagrachhari Sadar', 'Lakshmichhari',
            'Mahalchhari', 'Manikchhari', 'Matiranga', 'Panchhari', 'Ramgarh',
          ],
        ),
        BdDistrict(
          nameEn: 'Lakshmipur',
          nameBn: 'লক্ষ্মীপুর',
          upazilas: ['Kamalnagar', 'Lakshmipur Sadar', 'Raipur', 'Ramganj', 'Ramgati'],
        ),
        BdDistrict(
          nameEn: 'Noakhali',
          nameBn: 'নোয়াখালী',
          upazilas: [
            'Begumganj', 'Chatkhil', 'Companiganj', 'Hatiya', 'Kabirhat',
            'Noakhali Sadar', 'Senbagh', 'Sonaimuri', 'Subarnachar',
          ],
        ),
        BdDistrict(
          nameEn: 'Rangamati',
          nameBn: 'রাঙ্গামাটি',
          upazilas: [
            'Bagaichhari', 'Barkal', 'Belaichhari', 'Juraichhari', 'Kaptai',
            'Kawkhali', 'Langadu', 'Naniarchar', 'Rajasthali', 'Rangamati Sadar',
          ],
        ),
      ],
    ),
    BdDivision(
      nameEn: 'Rajshahi',
      nameBn: 'রাজশাহী',
      districts: [
        BdDistrict(
          nameEn: 'Bogura',
          nameBn: 'বগুড়া',
          upazilas: [
            'Adamdighi', 'Bogura Sadar', 'Dhunat', 'Dhupchanchia', 'Gabtali',
            'Kahaloo', 'Nandigram', 'Sariakandi', 'Shajahanpur', 'Sherpur',
            'Shibganj', 'Sonatala',
          ],
        ),
        BdDistrict(
          nameEn: 'Chapainawabganj',
          nameBn: 'চাঁপাইনবাবগঞ্জ',
          upazilas: ['Bholahat', 'Chapainawabganj Sadar', 'Gomastapur', 'Nachole', 'Shibganj'],
        ),
        BdDistrict(
          nameEn: 'Joypurhat',
          nameBn: 'জয়পুরহাট',
          upazilas: ['Akkelpur', 'Joypurhat Sadar', 'Kalai', 'Khetlal', 'Panchbibi'],
        ),
        BdDistrict(
          nameEn: 'Naogaon',
          nameBn: 'নওগাঁ',
          upazilas: [
            'Atrai', 'Badalgachhi', 'Dhamoirhat', 'Manda', 'Mohadevpur',
            'Naogaon Sadar', 'Niamatpur', 'Patnitala', 'Porsha', 'Raninagar', 'Sapahar',
          ],
        ),
        BdDistrict(
          nameEn: 'Natore',
          nameBn: 'নাটোর',
          upazilas: [
            'Bagatipara', 'Baraigram', 'Gurudaspur', 'Lalpur',
            'Naldanga', 'Natore Sadar', 'Singra',
          ],
        ),
        BdDistrict(
          nameEn: 'Pabna',
          nameBn: 'পাবনা',
          upazilas: [
            'Atgharia', 'Bera', 'Bhangura', 'Chatmohar', 'Faridpur',
            'Ishwardi', 'Pabna Sadar', 'Santhia', 'Sujanagar',
          ],
        ),
        BdDistrict(
          nameEn: 'Rajshahi',
          nameBn: 'রাজশাহী',
          upazilas: [
            'Bagha', 'Bagmara', 'Charghat', 'Durgapur', 'Godagari',
            'Mohanpur', 'Paba', 'Puthia', 'Tanore',
            'Boalia', 'Motihar', 'Rajpara', 'Shah Makhdum',
          ],
        ),
        BdDistrict(
          nameEn: 'Sirajganj',
          nameBn: 'সিরাজগঞ্জ',
          upazilas: [
            'Belkuchi', 'Chauhali', 'Kamarkhanda', 'Kazipur', 'Raiganj',
            'Shahjadpur', 'Sirajganj Sadar', 'Tarash', 'Ullahpara',
          ],
        ),
      ],
    ),
    BdDivision(
      nameEn: 'Khulna',
      nameBn: 'খুলনা',
      districts: [
        BdDistrict(
          nameEn: 'Bagerhat',
          nameBn: 'বাগেরহাট',
          upazilas: [
            'Bagerhat Sadar', 'Chitalmari', 'Fakirhat', 'Kachua', 'Mollahat',
            'Mongla', 'Morrelganj', 'Rampal', 'Sarankhola',
          ],
        ),
        BdDistrict(
          nameEn: 'Chuadanga',
          nameBn: 'চুয়াডাঙ্গা',
          upazilas: ['Alamdanga', 'Chuadanga Sadar', 'Damurhuda', 'Jibannagar'],
        ),
        BdDistrict(
          nameEn: 'Jashore',
          nameBn: 'যশোর',
          upazilas: [
            'Abhaynagar', 'Bagherpara', 'Chaugachha', 'Jashore Sadar',
            'Jhikargachha', 'Keshabpur', 'Manirampur', 'Sharsha',
          ],
        ),
        BdDistrict(
          nameEn: 'Jhenaidah',
          nameBn: 'ঝিনাইদহ',
          upazilas: [
            'Harinakunda', 'Jhenaidah Sadar', 'Kaliganj',
            'Kotchandpur', 'Maheshpur', 'Shailkupa',
          ],
        ),
        BdDistrict(
          nameEn: 'Khulna',
          nameBn: 'খুলনা',
          upazilas: [
            'Batiaghata', 'Dacope', 'Dighalia', 'Dumuria', 'Koyra',
            'Paikgachha', 'Phultala', 'Rupsha', 'Terokhada',
            'Daulatpur', 'Khalishpur', 'Khan Jahan Ali', 'Sonadanga',
          ],
        ),
        BdDistrict(
          nameEn: 'Kushtia',
          nameBn: 'কুষ্টিয়া',
          upazilas: ['Bheramara', 'Daulatpur', 'Khoksa', 'Kumarkhali', 'Kushtia Sadar', 'Mirpur'],
        ),
        BdDistrict(
          nameEn: 'Magura',
          nameBn: 'মাগুরা',
          upazilas: ['Magura Sadar', 'Mohammadpur', 'Shalikha', 'Sreepur'],
        ),
        BdDistrict(
          nameEn: 'Meherpur',
          nameBn: 'মেহেরপুর',
          upazilas: ['Gangni', 'Meherpur Sadar', 'Mujibnagar'],
        ),
        BdDistrict(
          nameEn: 'Narail',
          nameBn: 'নড়াইল',
          upazilas: ['Kalia', 'Lohagara', 'Narail Sadar'],
        ),
        BdDistrict(
          nameEn: 'Satkhira',
          nameBn: 'সাতক্ষীরা',
          upazilas: [
            'Assasuni', 'Debhata', 'Kalaroa', 'Kaliganj',
            'Satkhira Sadar', 'Shyamnagar', 'Tala',
          ],
        ),
      ],
    ),
    BdDivision(
      nameEn: 'Barishal',
      nameBn: 'বরিশাল',
      districts: [
        BdDistrict(
          nameEn: 'Barguna',
          nameBn: 'বরগুনা',
          upazilas: ['Amtali', 'Bamna', 'Barguna Sadar', 'Betagi', 'Patharghata', 'Taltali'],
        ),
        BdDistrict(
          nameEn: 'Barishal',
          nameBn: 'বরিশাল',
          upazilas: [
            'Agailjhara', 'Babuganj', 'Bakerganj', 'Banaripara',
            'Barishal Sadar', 'Gaurnadi', 'Hizla', 'Mehendiganj', 'Muladi', 'Wazirpur',
          ],
        ),
        BdDistrict(
          nameEn: 'Bhola',
          nameBn: 'ভোলা',
          upazilas: [
            'Bhola Sadar', 'Borhanuddin', 'Char Fasson', 'Daulatkhan',
            'Lalmohan', 'Manpura', 'Tazumuddin',
          ],
        ),
        BdDistrict(
          nameEn: 'Jhalokati',
          nameBn: 'ঝালকাঠি',
          upazilas: ['Jhalokati Sadar', 'Kathalia', 'Nalchity', 'Rajapur'],
        ),
        BdDistrict(
          nameEn: 'Patuakhali',
          nameBn: 'পটুয়াখালী',
          upazilas: [
            'Bauphal', 'Dashmina', 'Dumki', 'Galachipa',
            'Kalapara', 'Mirzaganj', 'Patuakhali Sadar', 'Rangabali',
          ],
        ),
        BdDistrict(
          nameEn: 'Pirojpur',
          nameBn: 'পিরোজপুর',
          upazilas: [
            'Bhandaria', 'Indurkani', 'Kawkhali', 'Mathbaria',
            'Nazirpur', 'Nesarabad', 'Pirojpur Sadar',
          ],
        ),
      ],
    ),
    BdDivision(
      nameEn: 'Sylhet',
      nameBn: 'সিলেট',
      districts: [
        BdDistrict(
          nameEn: 'Habiganj',
          nameBn: 'হবিগঞ্জ',
          upazilas: [
            'Ajmiriganj', 'Bahubal', 'Baniyachong', 'Chunarughat',
            'Habiganj Sadar', 'Lakhai', 'Madhabpur', 'Nabiganj', 'Shayestaganj',
          ],
        ),
        BdDistrict(
          nameEn: 'Moulvibazar',
          nameBn: 'মৌলভীবাজার',
          upazilas: [
            'Barlekha', 'Juri', 'Kamalganj', 'Kulaura',
            'Moulvibazar Sadar', 'Rajnagar', 'Sreemangal',
          ],
        ),
        BdDistrict(
          nameEn: 'Sunamganj',
          nameBn: 'সুনামগঞ্জ',
          upazilas: [
            'Bishwamvarpur', 'Chhatak', 'Derai', 'Dharamapasha', 'Dowarabazar',
            'Jagannathpur', 'Jamalganj', 'Shalla', 'Sunamganj Sadar',
            'Tahirpur', 'Dakshin Sunamganj', 'Madhyanagar',
          ],
        ),
        BdDistrict(
          nameEn: 'Sylhet',
          nameBn: 'সিলেট',
          upazilas: [
            'Balaganj', 'Beanibazar', 'Bishwanath', 'Companiganj', 'Dakshin Surma',
            'Fenchuganj', 'Golapganj', 'Gowainghat', 'Jaintiapur',
            'Kanaighat', 'Osmani Nagar', 'Sylhet Sadar', 'Zakiganj',
          ],
        ),
      ],
    ),
    BdDivision(
      nameEn: 'Rangpur',
      nameBn: 'রংপুর',
      districts: [
        BdDistrict(
          nameEn: 'Dinajpur',
          nameBn: 'দিনাজপুর',
          upazilas: [
            'Birampur', 'Birganj', 'Biral', 'Bochaganj', 'Chirirbandar',
            'Dinajpur Sadar', 'Fulbari', 'Ghoraghat', 'Hakimpur', 'Kaharole',
            'Khansama', 'Nawabganj', 'Parbatipur',
          ],
        ),
        BdDistrict(
          nameEn: 'Gaibandha',
          nameBn: 'গাইবান্ধা',
          upazilas: [
            'Fulchhari', 'Gaibandha Sadar', 'Gobindaganj', 'Palashbari',
            'Sadullapur', 'Saghata', 'Sundarganj',
          ],
        ),
        BdDistrict(
          nameEn: 'Kurigram',
          nameBn: 'কুড়িগ্রাম',
          upazilas: [
            'Bhurungamari', 'Char Rajibpur', 'Chilmari', 'Kurigram Sadar',
            'Nageshwari', 'Phulbari', 'Rajarhat', 'Raomari', 'Ulipur',
          ],
        ),
        BdDistrict(
          nameEn: 'Lalmonirhat',
          nameBn: 'লালমনিরহাট',
          upazilas: ['Aditmari', 'Hatibandha', 'Kaliganj', 'Lalmonirhat Sadar', 'Patgram'],
        ),
        BdDistrict(
          nameEn: 'Nilphamari',
          nameBn: 'নীলফামারী',
          upazilas: ['Dimla', 'Domar', 'Jaldhaka', 'Kishoreganj', 'Nilphamari Sadar', 'Saidpur'],
        ),
        BdDistrict(
          nameEn: 'Panchagarh',
          nameBn: 'পঞ্চগড়',
          upazilas: ['Atwari', 'Boda', 'Debiganj', 'Panchagarh Sadar', 'Tetulia'],
        ),
        BdDistrict(
          nameEn: 'Rangpur',
          nameBn: 'রংপুর',
          upazilas: [
            'Badarganj', 'Gangachhara', 'Kaunia', 'Mithapukur',
            'Pirgachha', 'Pirganj', 'Rangpur Sadar', 'Taraganj',
          ],
        ),
        BdDistrict(
          nameEn: 'Thakurgaon',
          nameBn: 'ঠাকুরগাঁও',
          upazilas: ['Baliadangi', 'Haripur', 'Pirganj', 'Ranisankail', 'Thakurgaon Sadar'],
        ),
      ],
    ),
    BdDivision(
      nameEn: 'Mymensingh',
      nameBn: 'ময়মনসিংহ',
      districts: [
        BdDistrict(
          nameEn: 'Jamalpur',
          nameBn: 'জামালপুর',
          upazilas: [
            'Bakshiganj', 'Dewanganj', 'Islampur', 'Jamalpur Sadar',
            'Madarganj', 'Melandaha', 'Sarishabari',
          ],
        ),
        BdDistrict(
          nameEn: 'Mymensingh',
          nameBn: 'ময়মনসিংহ',
          upazilas: [
            'Bhaluka', 'Dhobaura', 'Fulbaria', 'Gaffargaon', 'Gauripur',
            'Haluaghat', 'Ishwarganj', 'Muktagachha', 'Mymensingh Sadar',
            'Nandail', 'Phulpur', 'Tarakanda', 'Trishal',
          ],
        ),
        BdDistrict(
          nameEn: 'Netrokona',
          nameBn: 'নেত্রকোণা',
          upazilas: [
            'Atpara', 'Barhatta', 'Durgapur', 'Kalmakanda', 'Kendua',
            'Khaliajuri', 'Madan', 'Mohanganj', 'Netrokona Sadar', 'Purbadhala',
          ],
        ),
        BdDistrict(
          nameEn: 'Sherpur',
          nameBn: 'শেরপুর',
          upazilas: ['Jhenaigati', 'Nakla', 'Nalitabari', 'Sherpur Sadar', 'Sreebardi'],
        ),
      ],
    ),
  ];

  static BdDivision? findDivision(String? name) {
    if (name == null || name.trim().isEmpty) return null;
    final needle = name.trim().toLowerCase();
    for (final div in divisions) {
      if (div.nameEn.toLowerCase() == needle || div.nameBn == name.trim()) {
        return div;
      }
    }
    return null;
  }

  static List<BdDistrict> districtsForDivision(String? divisionName) {
    return findDivision(divisionName)?.districts ?? const [];
  }

  static BdDistrict? findDistrict(String? districtName, {String? divisionName}) {
    if (districtName == null || districtName.trim().isEmpty) return null;
    final needle = districtName.trim().toLowerCase();
    final scope = divisionName != null && divisionName.trim().isNotEmpty
        ? [if (findDivision(divisionName) != null) findDivision(divisionName)!]
        : divisions;
    for (final div in scope) {
      for (final dist in div.districts) {
        if (dist.nameEn.toLowerCase() == needle || dist.nameBn == districtName.trim()) {
          return dist;
        }
      }
    }
    return null;
  }

  static String? divisionForDistrict(String? districtName) {
    if (districtName == null || districtName.trim().isEmpty) return null;
    final needle = districtName.trim().toLowerCase();
    for (final div in divisions) {
      for (final dist in div.districts) {
        if (dist.nameEn.toLowerCase() == needle || dist.nameBn == districtName.trim()) {
          return div.nameEn;
        }
      }
    }
    return null;
  }

  static List<String> upazilasForDistrict(String? districtName, {String? divisionName}) {
    return findDistrict(districtName, divisionName: divisionName)?.upazilas ?? const [];
  }
}
