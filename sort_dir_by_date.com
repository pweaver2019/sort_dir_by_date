$!
$!      Sorts a directory by date.
$!      PRW 10-MAY-2004
$!
$!      Modified by Peter Weaver 7-APR-2005 to not use LIB$DT_FORMAT
$!	Modified by Peter Weaver 8-APR-2005 to fix the many bugs introduced
$!			with the 7-APR modifications
$!	Modified by Peter Weaver 22-FEB-2023 to not depend on a 80 column terminal width
$!
$! Define it just incase someone has something different, user_mode makes sure it only lasts for the Direcotry image
$!
$ ASSIGN LIB$DATE_FORMAT_001,-
   LIB$TIME_FORMAT_001 -
   LIB$DT_FORMAT/USER_MODE
$!
$ directx -  ! Ignore any DIR symbols
   /date=modified -
   /width=(file:80,display:132)-
   /out=sys$scratch:sort_date_'f$getjpi("","PID")'.tmp 'p1
$!
$ sort sys$scratch:sort_date_'f$getjpi("","PID")'.tmp tt: -
    /specification=sys$input:
!
!
!	Since the Collating Sequence maximum size is two characters
!	we define the last two characters of each month since they
!	are unique. So we are saying here;
!		- When a key is specified then sort the key based on
!			AN		! for JAN
!			EB		! for FEB
!			AR		! for MAR
!			...
!			EC		! for DEC
!			Space character
!			Dash character	! Because the "dayfield" key includes "-"
!			Colon		! In the "timefield" key
!			Period		! In the :timefield" key
!			0 through 9
!			FOLD		! Treat Upper and Lowercase letters the same
!			TIE_BREAK	! Recommended to use when using FOLD
!
!	The FOLD and TIE_BREAK are very important, when the /OMIT was added
!	it did not work until FOLD and TIE_BREAK were added and the /OMIT
!	was sometimes ignored.
!
/collating_sequence=(sequence=(
"AN","EB","AR","PR","AY","UN","UL","UG","EP","CT","OV","EC"," ","-",":",".","0"-"9"),
FOLD,TIE_BREAK)
!
!	Setup the fields, split the filename so we can use two lines for
!	longer names
!
!filename_here.txt;1                                                               27-APR-2000 11:09:29.79
!12345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890
/field=(name=filename1,position:1,size:19)	! The first 19 characters go into filename1
/field=(name=filename2,position:20,size:60)	! the next 60 characters go into filename2
/field=(name=filename3,position:1,size:79)	! Filename3 is the first 79 characters, combination of filename1 and filename2
/field=(name=dayfield,position:83,size:4)	! This will be 27-A
/field=(name=monthfield,position:87,size:2)	! This is the laast two character of the month, i.e. AN, EB, AR...
/field=(name=yearfield,position:90,size:4)	! This would be 2000
/field=(name=timefield,position=94,siz:12)	! This would be " 11:09:29.79" including the leading space
/field=(name=dash1,position:85,size:1)		! This is the "-" between the 17 and APR
/field=(name=dash2,position:89,size:1)		! This is the "-" between the APR and 2000
/field=(name=colon1,position:97,size:1)		! This is the ":" between the 11 and 09
/field=(name=colon2,position:100,size:1)	! This is the ":" between the 09 and 29
!
!	Define the fields that are static
!
/field=(name=cr,value:%D13,size:1,character)	! ASCII 13 is the Carriage Return
/field=(name=lf,value:%D10,size:1,character)	! ASCII 10 is the Linefeed
/field=(name=spaces02,value:"  ",size:02,character)  ! 2 spaces with the quotes
/field=(name=spaces21,value:"                     ",size:21,character)	! 21 spaces within the quotes
/field=(name=spaces60,value:"                                                            ",size:60,character) ! 60 spaces
!
!	this condition tests to see if we have a date on the line
!
/condition=(name=nodate,test=(dash1 ne "-"
				and dash2 ne "-"
				and colon1 ne ":"
				and colon2 ne ":"))
!
!	This condition tests to see if we have spaces in filename2, longname will be true if it is not equal to 60 spaces
!
/condition=(name=longname,test=(filename2 ne spaces60))
!
!	Key Fields
!
/key=yearfield					! The "0"-"9" in the Collating Sequence will handle this
/key=monthfield					! The Collating Sequence will sort this by AN, EB, AR...
/key=dayfield					! The "0"-"9" in the Collating Sequence will handle this
/key=timefield					! The "0"-"9" in the Collating Sequence will handle this
/omit=(condition=nodate)			! This drops any lines that do not have a "-" in positions 85 and 89 and a
!						! ":" in positions 97 and 100
!
!	Data Output
!
!	If Longname is true (there wer not 60 spaces in filename2) then put out filename3, which was defined
!	above as the first 79 characters of the input record, else just put out filename1, which was defined
!	above as the first 19 characters of the input record.
!
/data=(if longname then filename3 else filename1)
!
!	If Longname is true (there were not 60 spaces in filename2) then put out a carriage return and a
!	linefeed then 21 spaces. This will put the date on the next line.
!	If Longname was false then we just put out 2 spaces and the date will be on the same line
!	as the filename.
!
/data=(if longname then cr else "")
/data=(if longname then lf else "")
/data=(if longname then spaces21 else spaces02)
!
!	We already have the filename and either two spaces or a CR/LF with 21 spaces, now put out the date.
!
/data=dayfield
/data=monthfield
/data="-"
/data=yearfield
/data=timefield
!
!	End of the specification
$!
$!	Clean up the temp file.
$!
$ delete/nolog/noconfirm sys$scratch:sort_date_'f$getjpi("","PID")'.tmp.*
$!
